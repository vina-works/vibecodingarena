import 'package:flutter_test/flutter_test.dart';
import 'package:vca_subscription/src/data/repositories/supabase_subscription_repository.dart';

void main() {
  test("lit une ligne d'abonnement en essai sans carte", () {
    final s = subscriptionFromRow({
      'care_recipient_id': 'proche-1',
      'status': null,
      'trial_ends_at': '2026-12-20T10:00:00+00:00',
      'current_period_end': null,
    });

    expect(s.careRecipientId, 'proche-1');
    expect(s.status, isNull);
    expect(s.trialEndsAt, DateTime.utc(2026, 12, 20, 10));
    expect(s.currentPeriodEnd, isNull);
  });

  test('lit un abonnement actif', () {
    final s = subscriptionFromRow({
      'care_recipient_id': 'proche-1',
      'status': 'active',
      'trial_ends_at': '2026-12-06T10:00:00+00:00',
      'current_period_end': '2027-01-06T10:00:00.123456+00:00',
    });

    expect(s.status, 'active');
    expect(s.currentPeriodEnd?.isUtc, isTrue);
    expect(s.currentPeriodEnd?.year, 2027);
  });

  test("une date au décalage non UTC se lit au même instant", () {
    final s = subscriptionFromRow({'care_recipient_id': 'p', 'trial_ends_at': '2026-12-20T11:00:00+01:00'});
    expect(s.trialEndsAt, DateTime.utc(2026, 12, 20, 10));
  });

  test('sans les colonnes facultatives, rien ne casse', () {
    final s = subscriptionFromRow({'care_recipient_id': 'proche-1'});
    expect((s.status, s.trialEndsAt, s.currentPeriodEnd), (null, null, null));
  });
}
