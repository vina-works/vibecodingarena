import 'package:vca_shared/vca_shared.dart';

import '../entities/subscription.dart';
import '../repositories/subscription_repository.dart';

typedef GetSubscription = Future<Result<Subscription>> Function({required String careRecipientId});

GetSubscription makeGetSubscription({required SubscriptionRepository repository}) =>
    ({required String careRecipientId}) => repository.subscriptionOf(careRecipientId);
