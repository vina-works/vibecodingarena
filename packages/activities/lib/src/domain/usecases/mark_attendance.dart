import 'package:vca_shared/vca_shared.dart';

import '../entities/registration_record.dart';
import '../repositories/activity_management_repository.dart';

typedef MarkAttendance = Future<Result<RegistrationRecord>> Function({
  required String registrationId,
  required AttendanceStatus attendance,
  String? note,
});

/// Pointe la présence d'un inscrit (« Venu » / « Pas venu ») avec un court
/// message optionnel à l'intention de sa famille.
MarkAttendance makeMarkAttendance({
  required ActivityManagementRepository repository,
}) {
  return ({
    required String registrationId,
    required AttendanceStatus attendance,
    String? note,
  }) async {
    if (registrationId.trim().isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "Choisis d'abord l'inscription à pointer.",
        ),
      );
    }

    final trimmedNote = note?.trim() ?? '';
    if (trimmedNote.length > 500) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le message aux familles ne doit pas dépasser 500 caractères.',
        ),
      );
    }

    return repository.markAttendance(
      registrationId: registrationId.trim(),
      attendance: attendance,
      note: trimmedNote.isEmpty ? null : trimmedNote,
    );
  };
}
