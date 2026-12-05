import 'package:vca_shared/vca_shared.dart';

import '../entities/managed_activity.dart';
import '../repositories/activity_management_repository.dart';

typedef CancelActivity = Future<Result<ManagedActivity>> Function(
  String activityId,
);

CancelActivity makeCancelActivity({
  required ActivityManagementRepository repository,
}) {
  return (activityId) async {
    if (activityId.trim().isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "Choisis d'abord l'activité à annuler.",
        ),
      );
    }
    return repository.cancelActivity(activityId.trim());
  };
}
