import 'package:flutter_test/flutter_test.dart';
import 'package:vca_subscription/src/domain/entities/subscription.dart';

final _now = DateTime.utc(2026, 12, 6, 12);

Subscription _sub({String? status, DateTime? trialEndsAt}) =>
    Subscription(careRecipientId: 'proche-1', status: status, trialEndsAt: trialEndsAt);

void main() {
  group('essai en cours', () {
    test('compte les jours restants, arrondis au jour entamé', () {
      final sub = _sub(trialEndsAt: _now.add(const Duration(days: 13, hours: 1)));
      expect(sub.stateAt(_now), const TrialInProgress(daysLeft: 14));
    });

    test('un essai qui finit dans une minute laisse encore 1 jour', () {
      final sub = _sub(trialEndsAt: _now.add(const Duration(minutes: 1)));
      expect(sub.stateAt(_now), const TrialInProgress(daysLeft: 1));
    });

    test('un essai qui finit dans 30 secondes laisse encore 1 jour, jamais 0', () {
      final sub = _sub(trialEndsAt: _now.add(const Duration(seconds: 30)));
      expect(sub.stateAt(_now), const TrialInProgress(daysLeft: 1));
    });

    test('un essai pile à 14 jours en laisse 14', () {
      final sub = _sub(trialEndsAt: _now.add(const Duration(days: 14)));
      expect(sub.stateAt(_now), const TrialInProgress(daysLeft: 14));
    });

    test("un abonnement annulé garde l'essai acquis, comme has_active_access", () {
      final sub = _sub(status: 'canceled', trialEndsAt: _now.add(const Duration(days: 3)));
      expect(sub.stateAt(_now), const TrialInProgress(daysLeft: 3));
    });
  });

  group('abonnement actif', () {
    test('active donne accès, même si un essai court encore', () {
      final sub = _sub(status: 'active', trialEndsAt: _now.add(const Duration(days: 5)));
      expect(sub.stateAt(_now), const SubscriptionActive());
    });

    test("trialing (essai côté Stripe) donne accès, même l'essai de 14 jours passé", () {
      final sub = _sub(status: 'trialing', trialEndsAt: _now.subtract(const Duration(days: 2)));
      expect(sub.stateAt(_now), const SubscriptionActive());
    });
  });

  group('expiré', () {
    test('essai terminé sans abonnement', () {
      final sub = _sub(trialEndsAt: _now.subtract(const Duration(days: 1)));
      expect(sub.stateAt(_now), const SubscriptionExpired());
    });

    test("l'instant exact de la fin de l'essai est déjà expiré", () {
      expect(_sub(trialEndsAt: _now).stateAt(_now), const SubscriptionExpired());
    });

    test('sans date ni statut', () {
      expect(_sub().stateAt(_now), const SubscriptionExpired());
    });

    // Les statuts qui gardent un abonnement Stripe en vie sans donner l'accès actif : le
    // paiement se règle dans le portail, Checkout refuse d'en ouvrir un second (409).
    for (final status in ['past_due', 'unpaid', 'paused']) {
      test('$status ne donne pas accès mais garde un abonnement à régler', () {
        final sub = _sub(status: status, trialEndsAt: _now.subtract(const Duration(days: 1)));
        expect(sub.stateAt(_now), const SubscriptionExpired(hasLiveSubscription: true));
      });
    }

    for (final status in ['canceled', 'incomplete', 'incomplete_expired']) {
      test('$status ne donne pas accès et ne laisse rien à régler', () {
        final sub = _sub(status: status, trialEndsAt: _now.subtract(const Duration(days: 1)));
        expect(sub.stateAt(_now), const SubscriptionExpired());
      });
    }
  });
}
