import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/subscription.dart';
import '../domain/usecases/get_subscription.dart';
import '../domain/usecases/open_billing_portal.dart';
import '../domain/usecases/start_checkout.dart';
import 'trial_banner.dart';

/// Qui regarde l'écran. Trois textes, et un seul de ces trois peut acheter :
/// l'aidant principal. Le compte Aîné ne voit ni prix, ni bouton d'achat, ni bandeau d'essai
/// (il se vouvoie).
enum PaywallAudience { principal, member, elder }

/// L'écran de l'abonnement d'une personne aidée : l'essai qui court, l'accès qui s'est
/// arrêté, ou l'abonnement actif. Le paiement s'ouvre dans le navigateur (Stripe Checkout) :
/// l'écran relit l'abonnement au retour dans l'app, il ne suppose jamais que le paiement a réussi.
class PaywallPage extends StatefulWidget {
  const PaywallPage({
    super.key,
    required this.careRecipientId,
    required this.audience,
    required this.getSubscription,
    required this.startCheckout,
    required this.openBillingPortal,
    this.now = DateTime.now,
    this.careRecipientName,
    this.onSubscriptionRead,
  });

  final String careRecipientId;
  final PaywallAudience audience;
  final GetSubscription getSubscription;
  final StartCheckout startCheckout;
  final OpenBillingPortal openBillingPortal;

  /// L'heure courante, injectable pour les tests.
  final DateTime Function() now;

  /// Le prénom ou le nom de la personne aidée, pour les phrases qui la citent.
  final String? careRecipientName;

  /// Appelé avec l'état de l'abonnement à chaque lecture réussie : au chargement, à « Actualiser »,
  /// à « Réessayer », au retour dans l'app. Jamais sur une lecture en erreur, ni sur une réponse
  /// dépassée par une lecture plus récente. L'écran ne voit que lui-même : c'est ce rappel qui
  /// permet au cadre de l'app de rouvrir ses onglets dès que l'accès est actif.
  final ValueChanged<SubscriptionState>? onSubscriptionRead;

  @override
  State<PaywallPage> createState() => _PaywallPageState();
}

const _conflictText = "Un abonnement existe déjà pour ce cercle. Actualise dans un instant.";
const _checkoutOpened =
    "La page de paiement s'est ouverte dans ton navigateur. Une fois fini, reviens ici : l'écran se met à jour.";
const _portalOpened =
    "Le portail de l'abonnement s'est ouvert dans ton navigateur. Une fois fini, reviens ici : l'écran se met à jour.";

class _PaywallPageState extends State<PaywallPage> with WidgetsBindingObserver {
  /// Null pendant le premier chargement.
  Result<Subscription>? _subscription;
  bool _busy = false;
  String? _error;

  /// Ce que dit l'écran une fois la page Stripe ouverte, jusqu'à la prochaine lecture réussie.
  String? _info;

  /// Numéro de la dernière lecture lancée : une réponse plus ancienne que lui est ignorée.
  int _loadId = 0;

  bool get _isPrincipal => widget.audience == PaywallAudience.principal;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Au retour du navigateur, l'abonnement a peut-être changé : on le relit.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  SubscriptionState? _stateNow() => switch (_subscription) {
    Ok(:final value) => value.stateAt(widget.now()),
    _ => null,
  };

  /// [keepErrorIfUnchanged] : après un 409, la relecture ne doit pas effacer la phrase qui
  /// explique pourquoi rien n'a changé (le webhook n'a pas encore écrit l'abonnement).
  Future<void> _load({bool keepErrorIfUnchanged = false}) async {
    final id = ++_loadId;
    final before = _stateNow();
    final result = await widget.getSubscription(careRecipientId: widget.careRecipientId);
    // Deux lectures peuvent se croiser (retour du navigateur, puis « Actualiser ») : seule la
    // dernière lancée compte, sinon une vieille réponse réafficherait « S'abonner » après le paiement.
    if (!mounted || id != _loadId) return;
    setState(() {
      _subscription = result;
      if (result case Ok(:final value)) {
        if (keepErrorIfUnchanged && value.stateAt(widget.now()) == before) return;
        _error = null;
        _info = null;
      }
    });
    // Après le setState : le cadre peut remplacer cet écran dans la foulée.
    if (result case Ok(:final value)) widget.onSubscriptionRead?.call(value.stateAt(widget.now()));
  }

  void _retry() {
    setState(() => _subscription = null);
    _load();
  }

  Future<void> _open(Future<Result<void>> Function({required String careRecipientId}) action, String info) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final result = await action(careRecipientId: widget.careRecipientId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      result.when(
        ok: (_) => _info = info,
        // « Déjà abonné » : la phrase de la fonction renvoie vers un portail que l'écran n'offre pas
        // encore. L'écran dit plutôt ce qui se passe, et relit l'abonnement.
        err: (e) => _error = e.code == AppErrorCode.conflict ? _conflictText : e.message,
      );
    });
    // « Déjà abonné » veut dire que le webhook n'a peut-être pas encore écrit l'abonnement que
    // l'écran affiche : on le relit, pour proposer le portail plutôt qu'un second paiement.
    if (result case Err(error: AppError(code: AppErrorCode.conflict))) {
      await _load(keepErrorIfUnchanged: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Abonnement')),
      body: ListView(padding: const EdgeInsets.all(16), children: _content(context)),
    );
  }

  List<Widget> _content(BuildContext context) {
    final subscription = _subscription;
    if (subscription == null) {
      return const [Center(child: CircularProgressIndicator(semanticsLabel: "Chargement de l'abonnement"))];
    }
    return subscription.when(
      ok: (s) => _stateContent(context, s.stateAt(widget.now())),
      err: (error) => [
        // Le message de la data tutoie : le compte Aîné lit sa propre phrase, au vouvoiement.
        _live(
          context,
          widget.audience == PaywallAudience.elder
              ? "L'abonnement n'a pas pu être lu. Réessayez dans un instant."
              : error.message,
          isError: true,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: _retry, child: const Text('Réessayer')),
        ),
      ],
    );
  }

  List<Widget> _stateContent(BuildContext context, SubscriptionState state) {
    final theme = Theme.of(context);
    final name = widget.careRecipientName ?? (_isPrincipal ? 'ton proche' : 'la personne aidée');
    final elder = widget.audience == PaywallAudience.elder;
    final toSettle = state is SubscriptionExpired && state.hasLiveSubscription;
    return [
      switch (state) {
        // Décision d'Antoine (6 décembre) : le bandeau d'essai ne s'adresse qu'à la famille, qui
        // paie. Le compte Aîné ne voit aucun décompte ; son app rouvre de toute façon l'accueil.
        TrialInProgress() when elder => const SizedBox.shrink(),
        TrialInProgress(:final daysLeft) => TrialBanner(daysLeft: daysLeft),
        SubscriptionActive() => _title(theme, _isPrincipal ? 'Ton abonnement est actif.' : "L'abonnement est actif."),
        SubscriptionExpired() => _title(theme, toSettle ? "L'abonnement n'est plus actif" : "L'essai est terminé"),
      },
      const SizedBox(height: 12),
      if (state is SubscriptionExpired) Text(_expiredText(name, toSettle: toSettle)),
      if (state is TrialInProgress && _isPrincipal)
        Text("Abonne-toi dès maintenant pour continuer à utiliser le cercle de $name après l'essai."),
      if (_error case final error?) _live(context, error, isError: true),
      if (_info case final info?) _live(context, info),
      if (_isPrincipal) ..._principalActions(state),
    ];
  }

  /// Le titre de l'état, annoncé comme un titre par un lecteur d'écran.
  Widget _title(ThemeData theme, String text) =>
      Semantics(header: true, child: Text(text, style: theme.textTheme.titleLarge));

  String _expiredText(String name, {required bool toSettle}) => switch (widget.audience) {
    PaywallAudience.principal when toSettle => "Pour continuer à utiliser le cercle de $name, règle ton abonnement.",
    PaywallAudience.principal =>
      "Pour continuer à utiliser le cercle de $name, abonne-toi. Le paiement se fait en ligne.",
    PaywallAudience.member when toSettle =>
      "Demande à l'aidant principal de régler l'abonnement pour continuer à utiliser le cercle de $name.",
    PaywallAudience.member => "Demande à l'aidant principal de s'abonner pour continuer à utiliser le cercle de $name.",
    PaywallAudience.elder =>
      "Vous n'avez rien à faire pour l'instant. La personne de votre famille qui s'occupe de vous doit "
          "${toSettle ? "régler l'abonnement" : "s'abonner"}.",
  };

  List<Widget> _principalActions(SubscriptionState state) => [
    const SizedBox(height: 16),
    // Checkout refuse un second abonnement (409) tant qu'un abonnement Stripe est en vie,
    // même impayé : l'aidant le règle dans le portail.
    if (state is SubscriptionActive || (state is SubscriptionExpired && state.hasLiveSubscription))
      FilledButton(
        onPressed: _busy ? null : () => _open(widget.openBillingPortal, _portalOpened),
        child: const Text("Gérer l'abonnement"),
      )
    else
      FilledButton(
        onPressed: _busy ? null : () => _open(widget.startCheckout, _checkoutOpened),
        child: const Text("S'abonner"),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton(onPressed: _retry, child: const Text('Actualiser')),
    ),
  ];

  Widget _live(BuildContext context, String text, {bool isError = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Semantics(
      liveRegion: true,
      child: Text(text, style: isError ? TextStyle(color: Theme.of(context).colorScheme.error) : null),
    ),
  );
}
