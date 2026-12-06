import 'package:vca_shared/vca_shared.dart';

import '../repositories/visit_repository.dart';

typedef WithdrawVisit =
    Future<Result<void>> Function({required String activityId});

/// Retire une visite proposée, tant que la personne aidée n'a pas répondu.
WithdrawVisit makeWithdrawVisit({required VisitRepository repository}) =>
    ({required String activityId}) async {
      final trimmed = activityId.trim();
      if (trimmed.isEmpty) {
        return const Result.err(
          AppError(AppErrorCode.validation, "Cette visite n'existe plus."),
        );
      }
      return repository.withdrawVisit(activityId: trimmed);
    };
