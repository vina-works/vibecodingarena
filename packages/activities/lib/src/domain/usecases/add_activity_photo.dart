import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';
import '../repositories/activity_repository.dart';

typedef AddActivityPhoto = Future<Result<Activity>> Function({
  required String activityId,
  required String photoUrl,
});

AddActivityPhoto makeAddActivityPhoto({required ActivityRepository repository}) {
  return ({
    required String activityId,
    required String photoUrl,
  }) async {
    final cleanUrl = photoUrl.trim();
    final hasValidPrefix = cleanUrl.startsWith('https://') ||
        cleanUrl.startsWith('http://') ||
        cleanUrl.startsWith('data:image/');

    if (!hasValidPrefix || cleanUrl.length > 1000) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Indique une adresse de photo valide (http, https ou image encodée).',
        ),
      );
    }

    return repository.addActivityPhoto(
      activityId: activityId,
      photoUrl: cleanUrl,
    );
  };
}
