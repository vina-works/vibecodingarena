import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/src/domain/entities/subscription.dart';
import 'package:vca_subscription/src/domain/usecases/get_subscription.dart';
import 'package:vca_subscription/src/domain/usecases/open_billing_portal.dart';
import 'package:vca_subscription/src/domain/repositories/subscription_repository.dart';
import 'package:vca_subscription/src/domain/url_opener.dart';
import 'package:vca_subscription/src/domain/usecases/start_checkout.dart';

import 'fake_subscription_repository.dart';

typedef _Maker =
    Future<Result<void>> Function({required String careRecipientId}) Function({
      required SubscriptionRepository repository,
      required UrlOpener opener,
    });

AppError _errorOf(Result<Object?> result) => result.when(ok: (_) => fail('Une erreur était attendue'), err: (e) => e);

void main() {
  group('GetSubscription', () {
    test("rend l'abonnement de la personne aidée demandée", () async {
      final repository = FakeSubscriptionRepository()
        ..subscription = const Result.ok(Subscription(careRecipientId: 'proche-9', status: 'active'));
      final result = await makeGetSubscription(repository: repository)(careRecipientId: 'proche-9');

      expect(result.when(ok: (s) => s.status, err: (_) => null), 'active');
      expect(repository.asked, ['subscription:proche-9']);
    });

    test("relaie l'erreur du repository", () async {
      final repository = FakeSubscriptionRepository()
        ..subscription = const Result.err(AppError(AppErrorCode.notFound, 'Aucun abonnement.'));
      final result = await makeGetSubscription(repository: repository)(careRecipientId: 'proche-1');

      expect(_errorOf(result).code, AppErrorCode.notFound);
    });
  });

  for (final (name, make, asked) in <(String, _Maker, String)>[
    ('StartCheckout', makeStartCheckout, 'checkout'),
    ('OpenBillingPortal', makeOpenBillingPortal, 'portal'),
  ]) {
    group(name, () {
      Future<Result<void>> run(FakeSubscriptionRepository repository, FakeUrlOpener opener) =>
          make(repository: repository, opener: opener)(careRecipientId: 'proche-1');

      Result<Uri> urlResult(Uri url) => Result.ok(url);
      void giveUrl(FakeSubscriptionRepository r, Result<Uri> result) {
        if (asked == 'checkout') {
          r.checkout = result;
        } else {
          r.portal = result;
        }
      }

      test("ouvre dans le navigateur l'adresse rendue par le repository", () async {
        final repository = FakeSubscriptionRepository();
        final opener = FakeUrlOpener();
        giveUrl(repository, urlResult(Uri.parse('https://pay.example.test/page?x=1')));

        final result = await run(repository, opener);

        expect(result.isOk, isTrue);
        expect(opener.opened, [Uri.parse('https://pay.example.test/page?x=1')]);
        expect(repository.asked, ['$asked:proche-1']);
      });

      test("n'ouvre rien quand le repository échoue, et relaie son erreur", () async {
        final repository = FakeSubscriptionRepository();
        final opener = FakeUrlOpener();
        giveUrl(repository, const Result.err(AppError(AppErrorCode.forbidden, "Seul l'aidant principal peut payer.")));

        final result = await run(repository, opener);

        expect(_errorOf(result).code, AppErrorCode.forbidden);
        expect(_errorOf(result).message, "Seul l'aidant principal peut payer.");
        expect(opener.opened, isEmpty);
      });

      for (final url in ['http://pay.example.test/page', 'javascript:alert(1)', 'https:///sans-hote', '/relatif']) {
        test('refuse une adresse qui ne mène pas à une page https : $url', () async {
          final repository = FakeSubscriptionRepository();
          final opener = FakeUrlOpener();
          giveUrl(repository, urlResult(Uri.parse(url)));

          final result = await run(repository, opener);

          expect(_errorOf(result).code, AppErrorCode.unexpected);
          expect(opener.opened, isEmpty);
        });
      }

      test("dit une phrase quand le navigateur n'a pas pu s'ouvrir", () async {
        final repository = FakeSubscriptionRepository();
        final opener = FakeUrlOpener(opens: false);

        final result = await run(repository, opener);

        expect(_errorOf(result).code, AppErrorCode.unexpected);
        expect(_errorOf(result).message, contains('navigateur'));
      });
    });
  }
}
