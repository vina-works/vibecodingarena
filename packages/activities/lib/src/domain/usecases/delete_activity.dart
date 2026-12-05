import 'package:vca_shared/vca_shared.dart';

import '../repositories/activity_management_repository.dart';

typedef DeleteActivity = Future<Result<void>> Function(String activityId);

DeleteActivity makeDeleteActivity({
  required ActivityManagementRepository repository,
}) {
  return (String activityId) {
    if (activityId.trim().isEmpty) {
      return Future.value(
        const Result.err(
          AppError(AppErrorCode.validation, 'Activité introuvable.'),
        ),
      );
    }
    return repository.deleteActivity(activityId);
  };
}
