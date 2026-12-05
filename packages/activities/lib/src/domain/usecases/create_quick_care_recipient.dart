import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient_summary.dart';
import '../repositories/activity_management_repository.dart';

typedef CreateQuickCareRecipient = Future<Result<CareRecipientSummary>>
    Function({required String fullName});

CreateQuickCareRecipient makeCreateQuickCareRecipient({
  required ActivityManagementRepository repository,
}) {
  return ({required String fullName}) async {
    final cleanName = fullName.trim();
    if (cleanName.isEmpty || cleanName.length > 120) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le nom du proche doit faire entre 1 et 120 caractères.',
        ),
      );
    }
    return repository.createQuickCareRecipient(fullName: cleanName);
  };
}
