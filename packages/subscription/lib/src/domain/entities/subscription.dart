/// Les statuts de Stripe qui ouvrent l'accès actif. Même liste que `has_active_access()`
/// dans la migration `20261206160000_subscriptions.sql` : les deux changent ensemble.
const _statusesWithAccess = {'active', 'trialing'};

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
      // Le jour entamé compte : à 1 minute de la fin, il reste encore « 1 jour ».
      return TrialInProgress(daysLeft: (end.difference(now).inMinutes / Duration.minutesPerDay).ceil());
    }
    return const SubscriptionExpired();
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
  const SubscriptionExpired();

  @override
  bool operator ==(Object other) => other is SubscriptionExpired;

  @override
  int get hashCode => 2;
}
