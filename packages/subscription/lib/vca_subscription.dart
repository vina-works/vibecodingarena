/// API publique de la feature abonnement. Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart' show SubscriptionFeature;
export 'src/domain/entities/subscription.dart';
export 'src/domain/url_opener.dart';
export 'src/domain/usecases/get_subscription.dart' show GetSubscription;
export 'src/domain/usecases/open_billing_portal.dart' show OpenBillingPortal;
export 'src/domain/usecases/start_checkout.dart' show StartCheckout;
