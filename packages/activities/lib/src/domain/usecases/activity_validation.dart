import 'package:vca_shared/vca_shared.dart';

class ValidatedActivityFields {
  const ValidatedActivityFields({
    required this.title,
    required this.description,
    required this.location,
    required this.theme,
  });

  final String title;
  final String description;
  final String location;
  final String theme;
}

/// Validation partagée entre création et édition d'activité.
Result<ValidatedActivityFields> validateActivityFields({
  required String title,
  required String description,
  required DateTime startsAt,
  required DateTime endsAt,
  required String location,
  int? capacity,
  required String theme,
}) {
  final cleanTitle = title.trim();
  final cleanDescription = description.trim();
  final cleanLocation = location.trim();
  final cleanTheme = theme.trim();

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
  if (capacity != null && (capacity < 1 || capacity > 500)) {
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

  return Result.ok(
    ValidatedActivityFields(
      title: cleanTitle,
      description: cleanDescription,
      location: cleanLocation,
      theme: cleanTheme,
    ),
  );
}
