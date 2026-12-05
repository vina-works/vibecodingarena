import 'package:vca_shared/vca_shared.dart';

import '../entities/registration_record.dart';
import '../repositories/activity_management_repository.dart';

typedef ProposeManagedActivity = Future<Result<RegistrationRecord>> Function({
  required String activityId,
  required String careRecipientId,
});

ProposeManagedActivity makeProposeManagedActivity({
  required ActivityManagementRepository repository,
}) {
  return ({
    required String activityId,
    required String careRecipientId,
  }) async {
    if (activityId.trim().isEmpty || careRecipientId.trim().isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Choisis une activité et un proche à inscrire.',
        ),
      );
    }
    return repository.proposeActivity(
      activityId: activityId.trim(),
      careRecipientId: careRecipientId.trim(),
    );
  };
}
