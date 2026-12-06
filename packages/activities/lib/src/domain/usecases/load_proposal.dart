import 'package:vca_shared/vca_shared.dart';

import '../entities/activity_proposal.dart';
import '../repositories/proposal_repository.dart';

typedef LoadProposal =
    Future<Result<ActivityProposal?>> Function({
      required String careRecipientId,
    });

LoadProposal makeLoadProposal({required ProposalRepository repository}) =>
    ({required String careRecipientId}) async {
      final trimmed = careRecipientId.trim();
      if (trimmed.isEmpty) {
        return const Result.err(
          AppError(
            AppErrorCode.validation,
            "Votre compte n'est pas encore relié à votre fiche.",
          ),
        );
      }
      return repository.pendingProposal(careRecipientId: trimmed);
    };
