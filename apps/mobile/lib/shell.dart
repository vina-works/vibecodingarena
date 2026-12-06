import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';
import 'package:vca_tasks/vca_tasks.dart';

/// Ce dont le cadre a besoin pour vérifier l'abonnement de la personne aidée choisie.
/// Des fonctions plutôt que la feature, pour se tester sans client Supabase.
class SubscriptionGate {
  const SubscriptionGate({
    required this.getSubscription,
    required this.isPrincipal,
    required this.paywallPage,
    this.now = DateTime.now,
  });

  final GetSubscription getSubscription;

  /// Vrai quand l'utilisateur est l'aidant principal du cercle de cette personne aidée.
  final Future<Result<bool>> Function(String careRecipientId) isPrincipal;

  /// L'écran de l'abonnement, qui remplace Planning, Activités et Journal sans accès actif.
  final Widget Function(String careRecipientId, PaywallAudience audience) paywallPage;

  /// L'heure courante, injectable pour les tests.
  final DateTime Function() now;
}

/// Les features branchées dans l'app Famille. Chaque feature est tenue par son package.
class FamilyFeatures {
  const FamilyFeatures({
    required this.circle,
    required this.tasks,
    required this.activities,
    required this.journal,
    required this.dictation,
    required this.subscription,
    required this.isPrincipal,
  });

  final CircleFeature circle;
  final TasksFeature tasks;
  final ActivitiesFeature activities;
  final JournalFeature journal;
  final DictationFeature dictation;
  final SubscriptionFeature subscription;

  /// Vrai quand l'utilisateur est l'aidant principal de la personne aidée.
  final Future<Result<bool>> Function(String careRecipientId) isPrincipal;
}

/// Écran principal une fois connecté : quatre onglets, Cercle, Planning, Activités et Journal.
///
/// Il reçoit des fonctions qui construisent les pages, pour se tester sans client Supabase.
class FamilyShell extends StatefulWidget {
  const FamilyShell({
    super.key,
    required this.circlePage,
    required this.tasksPage,
    required this.activitiesPage,
    required this.journalPage,
    required this.dictationPage,
    this.documentPage,
    required this.subscriptionGate,
    required this.onSignOut,
  });

  FamilyShell.fromFeatures(FamilyFeatures features, {Key? key, required VoidCallback? onSignOut})
      : this(
          key: key,
          circlePage: (onSelected) => features.circle.page(onCareRecipientSelected: onSelected),
          tasksPage: (id) => features.tasks.page(careRecipientId: id),
          activitiesPage: (id) => features.activities.page(careRecipientId: id),
          journalPage: (id) => features.journal.page(careRecipientId: id),
          dictationPage: (id) => features.dictation.page(careRecipientId: id),
          documentPage: features.dictation.canScanDocument
              ? (id) => features.dictation.documentPage(careRecipientId: id)!
              : null,
          subscriptionGate: SubscriptionGate(
            getSubscription: features.subscription.getSubscription,
            isPrincipal: features.isPrincipal,
            paywallPage: (id, audience) =>
                features.subscription.paywallPage(careRecipientId: id, audience: audience),
          ),
          onSignOut: onSignOut,
        );

  final Widget Function(ValueChanged<String?> onCareRecipientSelected) circlePage;
  final Widget Function(String careRecipientId) tasksPage;
  final Widget Function(String careRecipientId) activitiesPage;
  final Widget Function(String careRecipientId) journalPage;

  /// Écran plein, ouvert depuis Planning par le bouton « Dicter ».
  final Widget Function(String careRecipientId) dictationPage;

  /// Écran plein, ouvert depuis Planning par le bouton « Lire un document ». Null quand la lecture OCR n'est pas configurée.
  final Widget Function(String careRecipientId)? documentPage;

  final SubscriptionGate subscriptionGate;

  /// Null pendant une opération en cours : le bouton est alors désactivé.
  final VoidCallback? onSignOut;

  @override
  State<FamilyShell> createState() => _FamilyShellState();
}

/// Ce que le cadre sait de l'abonnement de la personne aidée choisie.
sealed class _Access {
  const _Access();
}

/// Le planning, les activités et le journal sont ouverts. [daysLeft] n'est posé que pendant l'essai.
final class _Open extends _Access {
  const _Open({this.daysLeft});
  final int? daysLeft;
}

/// Pas d'accès actif, ou abonnement illisible : l'écran d'abonnement prend la place des trois onglets.
final class _Blocked extends _Access {
  const _Blocked(this.audience);
  final PaywallAudience audience;
}

/// L'accès est fermé mais le rôle de l'utilisateur ne s'est pas lu : on ne devine pas qui peut payer.
final class _RoleUnknown extends _Access {
  const _RoleUnknown(this.error);
  final AppError error;
}

class _FamilyShellState extends State<FamilyShell> with WidgetsBindingObserver {
  static const _planningTab = 1;

  int _tab = 0;

  /// La personne aidée choisie dans l'onglet Cercle. Planning, Activités et Journal en dépendent.
  String? _careRecipientId;

  /// Null tant que la première lecture de [_careRecipientId] n'est pas revenue : rien de protégé ne s'affiche.
  _Access? _access;

  /// Numéro de la dernière lecture lancée : une réponse plus ancienne que lui est ignorée.
  int _accessLoadId = 0;

  /// Change au retour de la dictée : le planning se recharge et montre les
  /// tâches que l'aidant vient d'enregistrer.
  int _planningVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Au retour du navigateur, le paiement a peut-être abouti : on relit l'abonnement sans
  /// vider l'écran, pour que les onglets reviennent d'eux-mêmes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final id = _careRecipientId;
    if (state == AppLifecycleState.resumed && id != null) _loadAccess(id);
  }

  void _selectCareRecipient(String? id) {
    if (id == _careRecipientId) return;
    setState(() {
      _careRecipientId = id;
      _access = null;
    });
    if (id == null) {
      _accessLoadId++;
    } else {
      _loadAccess(id);
    }
  }

  Future<void> _loadAccess(String id) async {
    final loadId = ++_accessLoadId;
    final gate = widget.subscriptionGate;
    final subscription = await gate.getSubscription(careRecipientId: id);
    // Le rôle ne sert qu'à choisir le texte de l'écran d'abonnement.
    final needsRole = switch (subscription) {
      Ok(:final value) => value.stateAt(gate.now()) is SubscriptionExpired,
      Err() => true,
    };
    final role = needsRole ? await gate.isPrincipal(id) : const Result<bool>.ok(false);
    // Deux lectures peuvent se croiser (changement de personne, retour dans l'app) : seule la dernière compte.
    if (!mounted || loadId != _accessLoadId) return;
    setState(() {
      _access = switch (subscription) {
        Ok(:final value) => switch (value.stateAt(gate.now())) {
            SubscriptionActive() => const _Open(),
            TrialInProgress(:final daysLeft) => _Open(daysLeft: daysLeft),
            SubscriptionExpired() => _blockedFor(role),
          },
        // Une lecture en erreur n'ouvre jamais l'accès : l'écran d'abonnement affiche l'erreur et « Réessayer ».
        Err() => _blockedFor(role),
      };
    });
  }

  _Access _blockedFor(Result<bool> role) => switch (role) {
        Ok(:final value) => _Blocked(value ? PaywallAudience.principal : PaywallAudience.member),
        Err(:final error) => _RoleUnknown(error),
      };

  Future<void> _openDictation(String id) =>
      _openFullScreen((id) => widget.dictationPage(id), id);

  Future<void> _openDocument(String id) => _openFullScreen(widget.documentPage, id);

  Future<void> _openFullScreen(Widget Function(String id)? page, String id) async {
    if (page == null) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page(id)));
    if (mounted) setState(() => _planningVersion++);
  }

  /// Planning, Activités ou Journal : [content] seulement quand l'accès est ouvert.
  Widget _gated(String id, Widget Function(String id) content) => switch (_access) {
        null => const Center(child: CircularProgressIndicator(semanticsLabel: "Chargement de l'abonnement")),
        _Open(:final daysLeft) => Column(
            children: [
              if (daysLeft != null)
                Padding(padding: const EdgeInsets.all(8), child: TrialBanner(daysLeft: daysLeft)),
              Expanded(child: content(id)),
            ],
          ),
        // La clé suit la personne aidée : l'écran d'abonnement retient son id à sa création.
        _Blocked(:final audience) =>
          KeyedSubtree(key: ValueKey(id), child: widget.subscriptionGate.paywallPage(id, audience)),
        _RoleUnknown(:final error) => _RoleError(error: error, onRetry: () => _loadAccess(id)),
      };

  @override
  Widget build(BuildContext context) {
    final id = _careRecipientId;
    final hasAccess = _access is _Open;
    final pages = [
      widget.circlePage(_selectCareRecipient),
      id == null
          ? const _NoCareRecipient()
          : _gated(id, (id) => KeyedSubtree(key: ValueKey(_planningVersion), child: widget.tasksPage(id))),
      id == null ? const _NoCareRecipient() : _gated(id, widget.activitiesPage),
      id == null ? const _NoCareRecipient() : _gated(id, widget.journalPage),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vibe Coding Arena'),
        actions: [
          if (_tab == _planningTab && id != null && hasAccess && widget.documentPage != null)
            IconButton(
              tooltip: 'Lire un document',
              onPressed: () => _openDocument(id),
              icon: const Icon(Icons.document_scanner_outlined),
            ),
          if (_tab == _planningTab && id != null && hasAccess)
            IconButton(
              tooltip: 'Dicter',
              onPressed: () => _openDictation(id),
              icon: const Icon(Icons.mic),
            ),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Cercle'),
          NavigationDestination(icon: Icon(Icons.event_note_outlined), label: 'Planning'),
          NavigationDestination(icon: Icon(Icons.local_activity_outlined), label: 'Activités'),
          NavigationDestination(icon: Icon(Icons.article_outlined), label: 'Journal'),
        ],
      ),
    );
  }
}

class _RoleError extends StatelessWidget {
  const _RoleError({required this.error, required this.onRetry});

  final AppError error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                error.message,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Réessayer')),
          ],
        ),
      ),
    );
  }
}

class _NoCareRecipient extends StatelessWidget {
  const _NoCareRecipient();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Crée ou choisis d\'abord un proche dans l\'onglet Cercle.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
