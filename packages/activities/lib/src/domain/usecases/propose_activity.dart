import 'package:vca_shared/vca_shared.dart';

import '../repositories/registration_repository.dart';

typedef ProposeActivity = Future<Result<void>> Function({
  required String activityId,
  required String careRecipientId,
});

/// Propose une activité à la personne aidée : l'inscription naît `proposee`,
/// jamais imposée. Une seconde proposition pour le même couple rend
/// [alreadyProposedError].
ProposeActivity makeProposeActivity({required RegistrationRepository repository}) =>
    ({required activityId, required careRecipientId}) async {
      if (careRecipientId.isEmpty) {
        return const Result.err(
          AppError(AppErrorCode.validation, "Choisis d'abord ton proche dans l'onglet Cercle."),
        );
      }
      return repository.proposeActivity(activityId: activityId, careRecipientId: careRecipientId);
    };
