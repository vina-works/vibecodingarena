import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/subscription.dart';
import '../domain/usecases/get_subscription.dart';
import '../domain/usecases/open_billing_portal.dart';
import '../domain/usecases/start_checkout.dart';
import 'trial_banner.dart';

/// Qui regarde l'écran. Trois textes, et un seul de ces trois peut acheter :
/// l'aidant principal. Le compte Aîné ne voit ni prix ni bouton d'achat (il se vouvoie).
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

  @override
  State<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends State<PaywallPage> with WidgetsBindingObserver {
  /// Null pendant le premier chargement.
  Result<Subscription>? _subscription;
  bool _busy = false;
  String? _error;
  bool _browserOpened = false;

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

  Future<void> _load() async {
    final result = await widget.getSubscription(careRecipientId: widget.careRecipientId);
    if (mounted) setState(() => _subscription = result);
  }

  void _retry() {
    setState(() => _subscription = null);
    _load();
  }

  Future<void> _open(Future<Result<void>> Function({required String careRecipientId}) action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await action(careRecipientId: widget.careRecipientId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      result.when(ok: (_) => _browserOpened = true, err: (e) => _error = e.message);
    });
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
        _live(context, error.message, isError: true),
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
    return [
      switch (state) {
        TrialInProgress(:final daysLeft) => TrialBanner(daysLeft: daysLeft, elder: elder),
        SubscriptionActive() => Text(
          _isPrincipal ? 'Ton abonnement est actif.' : "L'abonnement est actif.",
          style: theme.textTheme.titleLarge,
        ),
        SubscriptionExpired() => Text("L'essai est terminé", style: theme.textTheme.titleLarge),
      },
      const SizedBox(height: 12),
      if (state is SubscriptionExpired) Text(_expiredText(name)),
      if (state is TrialInProgress && _isPrincipal)
        const Text("Abonne-toi dès maintenant pour garder l'accès sans interruption après l'essai."),
      if (_error case final error?) _live(context, error, isError: true),
      if (_browserOpened && _isPrincipal)
        _live(
          context,
          "La page de paiement s'est ouverte dans ton navigateur. Une fois fini, reviens ici : l'écran se met à jour.",
        ),
      if (_isPrincipal) ..._principalActions(state),
    ];
  }

  String _expiredText(String name) => switch (widget.audience) {
    PaywallAudience.principal =>
      "Pour continuer à utiliser le cercle de $name, abonne-toi. Le paiement se fait en ligne.",
    PaywallAudience.member => "Demande à l'aidant principal de s'abonner pour continuer à utiliser le cercle de $name.",
    PaywallAudience.elder =>
      "Vous n'avez rien à faire pour l'instant. La personne de votre famille qui s'occupe de vous doit s'abonner.",
  };

  List<Widget> _principalActions(SubscriptionState state) => [
    const SizedBox(height: 16),
    if (state is SubscriptionActive)
      FilledButton(
        onPressed: _busy ? null : () => _open(widget.openBillingPortal),
        child: const Text("Gérer l'abonnement"),
      )
    else
      FilledButton(onPressed: _busy ? null : () => _open(widget.startCheckout), child: const Text("S'abonner")),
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
