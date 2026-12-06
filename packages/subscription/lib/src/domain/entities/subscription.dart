/// Les statuts de Stripe qui ouvrent l'accès actif. Même liste que `has_active_access()`
/// dans la migration `20261206160000_subscriptions.sql` : les deux changent ensemble.
const _statusesWithAccess = {'active', 'trialing'};

/// Les statuts où l'abonnement Stripe est en vie sans donner l'accès actif. Même liste que
/// `LIVE_STATUSES` de `create-checkout-session` (#258), moins `active` et `trialing`.
const _statusesToSettle = {'past_due', 'unpaid', 'paused'};

/// L'abonnement d'une personne aidée (voir « Abonnement » dans le glossaire).
class Subscription {
  const Subscription({required this.careRecipientId, this.status, this.trialEndsAt, this.currentPeriodEnd});

  final String careRecipientId;

  /// Le statut de Stripe, tel que la base le stocke. Null tant qu'aucun abonnement Stripe n'existe.
  final String? status;

  /// La fin de l'essai (voir « Essai » dans le glossaire).
  final DateTime? trialEndsAt;

  final DateTime? currentPeriodEnd;

  /// Où en est l'abonnement à l'instant [now]. Reprend la règle de `has_active_access()` :
  /// l'accès est ouvert si le statut est `active` ou `trialing`, ou si l'essai court encore.
  /// Le statut passe avant l'essai : un abonné n'a plus à voir de compte à rebours.
  SubscriptionState stateAt(DateTime now) {
    if (_statusesWithAccess.contains(status)) return const SubscriptionActive();
    final end = trialEndsAt;
    if (end != null && end.isAfter(now)) {
      // Le jour entamé compte : à 30 secondes de la fin, il reste encore « 1 jour », jamais 0.
      return TrialInProgress(daysLeft: (end.difference(now).inMicroseconds / Duration.microsecondsPerDay).ceil());
    }
    return SubscriptionExpired(hasLiveSubscription: _statusesToSettle.contains(status));
  }
}

/// Ce que l'écran doit savoir d'un abonnement, sans connaître les statuts de Stripe.
sealed class SubscriptionState {
  const SubscriptionState();
}

/// L'essai court encore, avec [daysLeft] jours (au moins 1).
final class TrialInProgress extends SubscriptionState {
  const TrialInProgress({required this.daysLeft});

  final int daysLeft;

  @override
  bool operator ==(Object other) => other is TrialInProgress && other.daysLeft == daysLeft;

  @override
  int get hashCode => daysLeft.hashCode;
}

/// L'abonnement est payé : l'accès actif est ouvert.
final class SubscriptionActive extends SubscriptionState {
  const SubscriptionActive();

  @override
  bool operator ==(Object other) => other is SubscriptionActive;

  @override
  int get hashCode => 1;
}

/// L'essai est fini et aucun abonnement ne donne l'accès actif.
final class SubscriptionExpired extends SubscriptionState {
  const SubscriptionExpired({this.hasLiveSubscription = false});

  /// Vrai quand un abonnement Stripe existe encore sans donner l'accès actif (`past_due`,
  /// `unpaid`, `paused`) : l'aidant principal le règle dans le portail, car Checkout refuse
  /// d'en ouvrir un second. Faux pour un essai fini ou un abonnement résilié : il s'abonne.
  final bool hasLiveSubscription;

  @override
  bool operator ==(Object other) => other is SubscriptionExpired && other.hasLiveSubscription == hasLiveSubscription;

  @override
  int get hashCode => Object.hash(2, hasLiveSubscription);
}
