import 'package:vca_shared/vca_shared.dart';

import '../entities/managed_activity.dart';
import '../repositories/activity_management_repository.dart';
import 'activity_validation.dart';

typedef UpdateActivity = Future<Result<ManagedActivity>> Function({
  required String activityId,
  required String title,
  required String description,
  required DateTime startsAt,
  required DateTime endsAt,
  required String location,
  required int capacity,
  required String theme,
  required bool stepFree,
  required bool companionWelcome,
});

UpdateActivity makeUpdateActivity({
  required ActivityManagementRepository repository,
}) {
  return ({
    required String activityId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    required int capacity,
    required String theme,
    required bool stepFree,
    required bool companionWelcome,
  }) async {
    if (activityId.trim().isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "Choisis d'abord l'activité à modifier.",
        ),
      );
    }

    final validated = validateActivityFields(
      title: title,
      description: description,
      startsAt: startsAt,
      endsAt: endsAt,
      location: location,
      capacity: capacity,
      theme: theme,
    );

    return validated.when(
      err: Result.err,
      ok: (fields) => repository.updateActivity(
        activityId: activityId.trim(),
        title: fields.title,
        description: fields.description,
        startsAt: startsAt,
        endsAt: endsAt,
        location: fields.location,
        capacity: capacity,
        theme: fields.theme,
        stepFree: stepFree,
        companionWelcome: companionWelcome,
      ),
    );
  };
}
