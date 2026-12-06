import 'package:vca_shared/vca_shared.dart';

import '../hosted_page.dart';
import '../repositories/subscription_repository.dart';
import '../url_opener.dart';

typedef StartCheckout = Future<Result<void>> Function({required String careRecipientId});

/// Ouvre Stripe Checkout dans le navigateur pour que l'aidant principal s'abonne. L'accès
/// actif ne change qu'au retour du webhook : l'écran relit l'abonnement, il ne le suppose pas.
StartCheckout makeStartCheckout({required SubscriptionRepository repository, required UrlOpener opener}) =>
    ({required String careRecipientId}) async => openHostedPage(await repository.checkoutUrl(careRecipientId), opener);
