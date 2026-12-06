import 'package:vca_shared/vca_shared.dart';

import '../entities/managed_activity.dart';
import '../repositories/activity_management_repository.dart';

typedef UploadActivityPhoto = Future<Result<ManagedActivity>> Function({
  required String activityId,
  required List<int> bytes,
  required String fileName,
  required String contentType,
});

const int _maxPhotoBytes = 5 * 1024 * 1024;

/// Les types que le bucket `activity-photos` accepte (`allowed_mime_types`) : un
/// autre type d'image serait refusé par Storage, sans phrase claire pour l'utilisateur.
const _allowedPhotoTypes = {'image/jpeg', 'image/png', 'image/webp'};

UploadActivityPhoto makeUploadActivityPhoto({
  required ActivityManagementRepository repository,
}) {
  return ({
    required String activityId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) async {
    if (bytes.isEmpty) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Le fichier sélectionné est vide.'),
      );
    }
    if (bytes.length > _maxPhotoBytes) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "L'image ne doit pas dépasser 5 Mo.",
        ),
      );
    }
    final cleanType = contentType.trim().toLowerCase();
    if (!_allowedPhotoTypes.contains(cleanType)) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Choisis un fichier image (JPG, PNG ou WebP).',
        ),
      );
    }
    final cleanName = fileName.trim().isEmpty ? 'photo.jpg' : fileName.trim();
    return repository.uploadActivityPhoto(
      activityId: activityId,
      bytes: bytes,
      fileName: cleanName,
      contentType: cleanType,
    );
  };
}
