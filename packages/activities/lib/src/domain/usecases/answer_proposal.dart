import 'package:vca_shared/vca_shared.dart';

import '../entities/activity_proposal.dart';
import '../repositories/proposal_repository.dart';

typedef AnswerProposal =
    Future<Result<ActivityProposal>> Function({
      required String registrationId,
      required bool accepted,
    });

AnswerProposal makeAnswerProposal({required ProposalRepository repository}) =>
    ({required String registrationId, required bool accepted}) async {
      final trimmed = registrationId.trim();
      if (trimmed.isEmpty) {
        return const Result.err(
          AppError(AppErrorCode.validation, "Cette proposition n'existe plus."),
        );
      }
      return repository.answerProposal(
        registrationId: trimmed,
        accepted: accepted,
      );
    };
