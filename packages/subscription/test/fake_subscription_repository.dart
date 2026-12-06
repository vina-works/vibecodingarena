import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/src/domain/entities/subscription.dart';
import 'package:vca_subscription/src/domain/repositories/subscription_repository.dart';
import 'package:vca_subscription/src/domain/url_opener.dart';

class FakeSubscriptionRepository implements SubscriptionRepository {
  Result<Subscription> subscription = const Result.ok(Subscription(careRecipientId: 'proche-1'));
  Result<Uri> checkout = Result.ok(Uri.parse('https://checkout.stripe.com/c/pay/cs_test_1'));
  Result<Uri> portal = Result.ok(Uri.parse('https://billing.stripe.com/p/session/test_1'));

  final asked = <String>[];

  @override
  Future<Result<Subscription>> subscriptionOf(String careRecipientId) async {
    asked.add('subscription:$careRecipientId');
    return subscription;
  }

  @override
  Future<Result<Uri>> checkoutUrl(String careRecipientId) async {
    asked.add('checkout:$careRecipientId');
    return checkout;
  }

  @override
  Future<Result<Uri>> billingPortalUrl(String careRecipientId) async {
    asked.add('portal:$careRecipientId');
    return portal;
  }
}

class FakeUrlOpener implements UrlOpener {
  FakeUrlOpener({this.opens = true});

  final bool opens;
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return opens;
  }
}
