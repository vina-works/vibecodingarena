import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_messages/vca_messages.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';
import 'package:vca_tasks/vca_tasks.dart';

import 'family_recaps_page.dart';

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

  /// L'écran de l'abonnement, qui remplace les onglets de la personne aidée sans accès actif.
  /// Il rend au cadre l'état de chacune de ses lectures réussies (« Actualiser », « Réessayer »),
  /// pour que les onglets s'ouvrent dès que l'accès est actif, sans autre geste.
  final Widget Function(
    String careRecipientId,
    PaywallAudience audience,
    ValueChanged<SubscriptionState> onSubscriptionRead,
  )
  paywallPage;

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
    this.recap,
    this.openRecapUrl,
    this.messages,
  });

  final CircleFeature circle;
  final TasksFeature tasks;
  final ActivitiesFeature activities;
  final JournalFeature journal;
  final DictationFeature dictation;
  final SubscriptionFeature subscription;
  final RecapUseCases? recap;
  final RecapUrlOpener? openRecapUrl;
  final MessagesFeature? messages;
}

/// Écran principal une fois connecté : Accueil (la semaine), Planning, Cercle au centre sur le dôme,
/// Activités, qui garde le Journal en second onglet (À venir, puis Journal : la même activité, avant
/// et après), et Équité.
///
/// Il reçoit des fonctions qui construisent les pages, pour se tester sans client Supabase.
class FamilyShell extends StatefulWidget {
  const FamilyShell({
    super.key,
    required this.circlePage,
    this.messagesPage,
    required this.tasksPage,
    required this.activitiesPage,
    required this.journalPage,
    required this.weekPage,
    required this.equityPage,
    required this.dictationPage,
    this.documentPage,
    this.recapsPage,
    required this.subscriptionGate,
    required this.onSignOut,
  });

  FamilyShell.fromFeatures(FamilyFeatures features, {Key? key, required VoidCallback? onSignOut})
      : this(
          key: key,
          circlePage: (onSelected) => features.circle.page(onCareRecipientSelected: onSelected),
          messagesPage: features.messages == null
              ? null
              : (id) => features.messages!.page(careRecipientId: id),
          tasksPage: (id) => features.tasks.page(careRecipientId: id),
          activitiesPage: (id) => features.activities.page(careRecipientId: id),
          journalPage: (id) => features.journal.page(careRecipientId: id),
          weekPage: (id) => features.tasks.weekPage(careRecipientId: id),
          equityPage: (id) => features.tasks.equityPage(careRecipientId: id),
          dictationPage: (id) => features.dictation.page(careRecipientId: id),
          documentPage: features.dictation.canScanDocument
              ? (id) => features.dictation.documentPage(careRecipientId: id)!
              : null,
          recapsPage: features.recap == null
              ? null
              : (id) => FamilyRecapsPage(
                    careRecipientId: id,
                    useCases: features.recap!,
                    onOpenUrl: features.openRecapUrl,
                  ),
          subscriptionGate: SubscriptionGate(
            getSubscription: features.subscription.getSubscription,
            isPrincipal: features.circle.isPrincipal,
            paywallPage: (id, audience, onSubscriptionRead) => features.subscription.paywallPage(
              careRecipientId: id,
              audience: audience,
              onSubscriptionRead: onSubscriptionRead,
            ),
          ),
          onSignOut: onSignOut,
        );

  final Widget Function(ValueChanged<String?> onCareRecipientSelected) circlePage;

  /// Le fil du cercle du proche choisi, écran principal de Cercle (maquette aidant-cercle).
  /// Le cercle (choix du proche, membres, réglages) passe derrière une action de l'en-tête.
  /// Null : Cercle reste le cercle seul.
  final Widget Function(String careRecipientId)? messagesPage;
  final Widget Function(String careRecipientId) tasksPage;
  final Widget Function(String careRecipientId) activitiesPage;
  final Widget Function(String careRecipientId) journalPage;
  final Widget Function(String careRecipientId) weekPage;
  final Widget Function(String careRecipientId) equityPage;

  /// Écran plein, ouvert depuis Planning par le bouton « Dicter ».
  final Widget Function(String careRecipientId) dictationPage;

  /// Écran plein, ouvert depuis Planning par le bouton « Lire un document ». Null quand la lecture OCR n'est pas configurée.
  final Widget Function(String careRecipientId)? documentPage;

  /// Écran plein affichant les Carnets du mois du proche choisi.
  final Widget Function(String careRecipientId)? recapsPage;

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

/// Les onglets de la personne aidée sont ouverts. [daysLeft] n'est posé que pendant l'essai.
final class _Open extends _Access {
  const _Open({this.daysLeft});
  final int? daysLeft;
}

/// Pas d'accès actif, ou abonnement illisible : l'écran d'abonnement prend la place de Planning et d'Activités.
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
  static const _weekTab = 0;
  static const _planningTab = 1;
  static const _cercleTab = 2;
  static const _activitiesTab = 3;
  static const _equityTab = 4;

  // On arrive sur Cercle : les autres onglets attendent qu'un proche y soit choisi.
  int _tab = _cercleTab;

  /// La personne aidée choisie dans l'onglet Cercle. Tous les autres onglets en dépendent.
  String? _careRecipientId;

  /// Vrai quand l'aidant a ouvert le cercle par l'en-tête, au lieu du fil.
  bool _circleOpened = false;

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
    // Lu une fois : si l'essai finit pendant la lecture du rôle, l'état et le texte restent d'accord.
    final state = switch (subscription) {
      Ok(:final value) => value.stateAt(gate.now()),
      Err() => null,
    };
    // Le rôle ne sert qu'à choisir le texte de l'écran d'abonnement.
    final needsRole = state == null || state is SubscriptionExpired;
    final role = needsRole ? await gate.isPrincipal(id) : const Result<bool>.ok(false);
    // Deux lectures peuvent se croiser (changement de personne, retour dans l'app) : seule la dernière compte.
    if (!mounted || loadId != _accessLoadId) return;
    // Une relecture en erreur garde l'état affiché : elle ne ferme pas des écrans ouverts (leurs saisies
    // seraient perdues) et ne remplace pas l'écran d'abonnement par une erreur. La première lecture,
    // elle, ne les ouvre jamais sur une erreur. La base reste la barrière (RLS).
    if (state == null && _access != null) return;
    setState(() {
      _access = switch (state) {
        SubscriptionActive() => const _Open(),
        TrialInProgress(:final daysLeft) => _Open(daysLeft: daysLeft),
        SubscriptionExpired() || null => _blockedFor(role),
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

  void _openRecaps(String id) {
    final page = widget.recapsPage;
    if (page == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page(id)),
    );
  }

  Future<void> _openFullScreen(Widget Function(String id)? page, String id) async {
    if (page == null) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page(id)));
    if (mounted) setState(() => _planningVersion++);
  }

  /// Un onglet de la personne aidée (tous sauf Cercle) : [content] seulement quand l'accès est ouvert. L'écran d'abonnement
  /// ne se construit que sur l'onglet [tab] affiché : un seul à la fois, relu à chaque visite.
  Widget _gated(String id, int tab, Widget Function(String id) content) => switch (_access) {
        null => const Center(child: CircularProgressIndicator(semanticsLabel: "Chargement de l'abonnement")),
        _Open(:final daysLeft) => Column(
            children: [
              if (daysLeft != null)
                Padding(padding: const EdgeInsets.all(8), child: TrialBanner(daysLeft: daysLeft)),
              Expanded(child: content(id)),
            ],
          ),
        _Blocked(:final audience) =>
          _tab == tab
              ? widget.subscriptionGate.paywallPage(id, audience, (state) => _openIfActive(id, state))
              : const SizedBox.shrink(),
        _RoleUnknown(:final error) => _RoleError(
            error: error,
            onRetry: () {
              setState(() => _access = null);
              _loadAccess(id);
            },
          ),
      };

  /// Cercle : le fil du proche choisi, gardé par l'accès actif, ou le cercle. Sans proche choisi,
  /// le cercle s'affiche : c'est là qu'on le choisit ou le crée. Les deux restent montés, pour ne
  /// perdre ni une saisie ni le choix en passant de l'un à l'autre.
  Widget _circleTab(String? id) {
    final circle = widget.circlePage(_selectCareRecipient);
    final messages = widget.messagesPage;
    if (messages == null) return circle;
    return IndexedStack(
      index: _showsMessages ? 1 : 0,
      children: [circle, id == null ? const SizedBox.shrink() : _gated(id, _cercleTab, messages)],
    );
  }

  bool get _showsMessages =>
      widget.messagesPage != null && _careRecipientId != null && !_circleOpened;

  /// Quand le fil est branché, le cercle se distingue du fil par son surtitre.
  String? get _circleSurtitre =>
      widget.messagesPage == null || _showsMessages ? null : 'Proches et réglages';

  /// L'écran d'abonnement vient de lire l'abonnement (« Actualiser », « Réessayer ») : si l'accès est
  /// actif, les onglets s'ouvrent sans autre geste. Il ne referme jamais rien : l'écran d'abonnement
  /// ne s'affiche que cadre fermé, et la lecture du cadre reste seule à fermer.
  void _openIfActive(String id, SubscriptionState state) {
    if (id != _careRecipientId || _access is! _Blocked) return;
    final access = switch (state) {
      SubscriptionActive() => const _Open(),
      TrialInProgress(:final daysLeft) => _Open(daysLeft: daysLeft),
      SubscriptionExpired() => null,
    };
    if (access == null) return;
    // Une lecture du cadre lancée avant celle de l'écran ne doit pas rendre l'accès fermé après coup.
    _accessLoadId++;
    setState(() => _access = access);
  }

  /// Le paiement se fait hors de l'app et l'écran d'abonnement se relit seul : le cadre ne le voit
  /// pas. Toucher un onglet fermé relit donc l'abonnement, pour que les écrans s'ouvrent dès l'accès actif.
  void _selectTab(int tab) {
    setState(() => _tab = tab);
    final id = _careRecipientId;
    if (id != null && tab != _cercleTab && _access != null && _access is! _Open) _loadAccess(id);
  }

  static const _mois = [
    'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin',
    'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre',
  ];

  /// L'en-tête de chaque onglet, d'après les maquettes (docs/marque/ecrans).
  /// Les titres évitent le libellé de l'onglet : la barre le dit déjà.
  ({String titre, String? surtitre, bool foret}) _enTeteDe(int tab) {
    final mois = _mois[widget.subscriptionGate.now().month - 1];
    return switch (tab) {
      _weekTab => (titre: 'Les 7 jours', surtitre: 'Pour tout le cercle', foret: true),
      _planningTab => (
          titre: '$mois ${widget.subscriptionGate.now().year}',
          surtitre: 'Le planning',
          foret: false,
        ),
      _activitiesTab => (titre: 'Sorties et ateliers', surtitre: 'À faire ensemble', foret: true),
      _equityTab => (titre: mois, surtitre: 'Équité, ce mois-ci', foret: false),
      _ => (titre: 'Le cercle', surtitre: _circleSurtitre, foret: false),
    };
  }

  @override
  Widget build(BuildContext context) {
    final id = _careRecipientId;
    final hasAccess = _access is _Open;
    final pages = [
      id == null ? const _NoCareRecipient() : _gated(id, _weekTab, widget.weekPage),
      id == null
          ? const _NoCareRecipient()
          : _gated(id, _planningTab,
              (id) => KeyedSubtree(key: ValueKey(_planningVersion), child: widget.tasksPage(id))),
      _circleTab(id),
      // Les deux onglets d'Activités sont gardés chacun : la barre À venir / Journal garde son état.
      _ActivitiesTabs(
        upcoming: id == null ? const _NoCareRecipient() : _gated(id, _activitiesTab, widget.activitiesPage),
        journal: id == null ? const _NoCareRecipient() : _gated(id, _activitiesTab, widget.journalPage),
      ),
      id == null ? const _NoCareRecipient() : _gated(id, _equityTab, widget.equityPage),
    ];
    final enTete = _enTeteDe(_tab);
    return Scaffold(
      body: Column(
        children: [
          SimoneEnTete(
            titre: enTete.titre,
            surtitre: enTete.surtitre,
            foret: enTete.foret,
            actions: [
                if (id != null && hasAccess && widget.recapsPage != null)
                  IconButton(
                    tooltip: 'Carnets du mois',
                    onPressed: () => _openRecaps(id),
                    icon: const Icon(Icons.auto_stories_outlined),
                  ),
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
                if (_tab == _cercleTab && id != null && widget.messagesPage != null)
                  _circleOpened
                      ? IconButton(
                          tooltip: 'Revenir au fil',
                          onPressed: () => setState(() => _circleOpened = false),
                          icon: const Icon(Icons.forum_outlined),
                        )
                      : IconButton(
                          tooltip: 'Proches, membres et réglages',
                          onPressed: () => setState(() => _circleOpened = true),
                          icon: const Icon(Icons.manage_accounts_outlined),
                        ),
                IconButton(
                  tooltip: 'Se déconnecter',
                  onPressed: widget.onSignOut,
                  icon: const Icon(Icons.logout),
                ),
            ],
          ),
          Expanded(child: IndexedStack(index: _tab, children: pages)),
        ],
      ),
      bottomNavigationBar: SimoneBarre(
        selectedIndex: _tab,
        centre: _cercleTab,
        onDestinationSelected: _selectTab,
        destinations: const [
          SimoneDestination(icon: Icons.home_outlined, selectedIcon: Icons.home, label: 'Accueil'),
          SimoneDestination(
            icon: Icons.calendar_month_outlined,
            selectedIcon: Icons.calendar_month,
            label: 'Planning',
          ),
          SimoneDestination(icon: Icons.people_outline, label: 'Cercle'),
          SimoneDestination(
            icon: Icons.local_activity_outlined,
            selectedIcon: Icons.local_activity,
            label: 'Activités',
          ),
          SimoneDestination(icon: Icons.balance_outlined, selectedIcon: Icons.balance, label: 'Équité'),
        ],
      ),
    );
  }
}

/// Activités en deux onglets : ce qui est à venir, puis le Journal de ce qui a eu lieu.
class _ActivitiesTabs extends StatelessWidget {
  const _ActivitiesTabs({required this.upcoming, required this.journal});

  final Widget upcoming;
  final Widget journal;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'À venir'),
              Tab(text: 'Journal'),
            ],
          ),
          Expanded(child: TabBarView(children: [upcoming, journal])),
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
