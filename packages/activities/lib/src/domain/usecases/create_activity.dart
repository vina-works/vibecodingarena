import 'package:vca_shared/vca_shared.dart';

import '../entities/managed_activity.dart';
import '../repositories/activity_management_repository.dart';
import 'activity_validation.dart';

typedef CreateActivity = Future<Result<ManagedActivity>> Function({
  required String organizationId,
  required String title,
  required String description,
  required DateTime startsAt,
  required DateTime endsAt,
  required String location,
  required int capacity,
  required String theme,
  bool stepFree,
  bool companionWelcome,
});

CreateActivity makeCreateActivity({
  required ActivityManagementRepository repository,
}) {
  return ({
    required String organizationId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    required int capacity,
    required String theme,
    bool stepFree = false,
    bool companionWelcome = true,
  }) async {
    if (organizationId.trim().isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Inscris ta structure avant de publier.',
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
      ok: (fields) => repository.createActivity(
        organizationId: organizationId.trim(),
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
