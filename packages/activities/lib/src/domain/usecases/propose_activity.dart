import 'package:vca_shared/vca_shared.dart';

import '../entities/registration.dart';
import '../repositories/activity_repository.dart';

typedef ProposeActivity = Future<Result<Registration>> Function({
  required String activityId,
  required String careRecipientId,
});

ProposeActivity makeProposeActivity({required ActivityRepository repository}) {
  return ({
    required String activityId,
    required String careRecipientId,
  }) async {
    if (activityId.trim().isEmpty || careRecipientId.trim().isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Choisis une activité et un proche à inscrire.',
        ),
      );
    }
    return repository.proposeActivity(
      activityId: activityId.trim(),
      careRecipientId: careRecipientId.trim(),
    );
  };
}
