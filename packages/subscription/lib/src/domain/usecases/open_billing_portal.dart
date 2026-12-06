import 'package:vca_shared/vca_shared.dart';

import '../hosted_page.dart';
import '../repositories/subscription_repository.dart';
import '../url_opener.dart';

typedef OpenBillingPortal = Future<Result<void>> Function({required String careRecipientId});

/// Ouvre le portail Stripe dans le navigateur, où l'aidant principal change sa carte ou résilie.
OpenBillingPortal makeOpenBillingPortal({required SubscriptionRepository repository, required UrlOpener opener}) =>
    ({required String careRecipientId}) async =>
        openHostedPage(await repository.billingPortalUrl(careRecipientId), opener);
