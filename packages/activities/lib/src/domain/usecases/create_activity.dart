import 'package:vca_shared/vca_shared.dart';

import '../entities/managed_activity.dart';
import '../repositories/activity_management_repository.dart';

typedef CreateActivity = Future<Result<ManagedActivity>> Function({
  required String organizationId,
  required String title,
  required String description,
  required DateTime startsAt,
  required DateTime endsAt,
  required String location,
  required int capacity,
  required String theme,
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
  }) async {
    final cleanTitle = title.trim();
    final cleanDescription = description.trim();
    final cleanLocation = location.trim();
    final cleanTheme = theme.trim();

    if (organizationId.trim().isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Inscris ta structure avant de publier.',
        ),
      );
    }
    if (cleanTitle.length < 2 || cleanTitle.length > 120) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le titre doit faire entre 2 et 120 caractères.',
        ),
      );
    }
    if (cleanDescription.length > 1000) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'La description ne doit pas dépasser 1000 caractères.',
        ),
      );
    }
    if (endsAt.isBefore(startsAt)) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "La fin de l'activité doit suivre son début.",
        ),
      );
    }
    if (cleanLocation.length < 2 || cleanLocation.length > 200) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le lieu doit faire entre 2 et 200 caractères.',
        ),
      );
    }
    if (capacity < 1 || capacity > 500) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le nombre de places doit être compris entre 1 et 500.',
        ),
      );
    }
    if (cleanTheme.length < 2 || cleanTheme.length > 60) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le thème doit faire entre 2 et 60 caractères.',
        ),
      );
    }

    return repository.createActivity(
      organizationId: organizationId.trim(),
      title: cleanTitle,
      description: cleanDescription,
      startsAt: startsAt,
      endsAt: endsAt,
      location: cleanLocation,
      capacity: capacity,
      theme: cleanTheme,
    );
  };
}
