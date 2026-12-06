import 'package:vca_shared/vca_shared.dart';

import '../repositories/visit_cancellation_repository.dart';

typedef CancelVisit = Future<Result<void>> Function({
  required String registrationId,
});

CancelVisit makeCancelVisit({
  required VisitCancellationRepository repository,
}) => ({required String registrationId}) async {
  final trimmed = registrationId.trim();
  if (trimmed.isEmpty) {
    return const Result.err(
      AppError(AppErrorCode.validation, "Cette visite n'existe plus."),
    );
  }
  return repository.cancelVisit(registrationId: trimmed);
};
