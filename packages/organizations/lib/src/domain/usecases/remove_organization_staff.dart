import 'package:vca_shared/vca_shared.dart';

import '../repositories/organization_repository.dart';

typedef RemoveOrganizationStaff = Future<Result<void>> Function({
  required String profileId,
});

/// Retire un collègue de la structure après vérification de l'identifiant.
RemoveOrganizationStaff makeRemoveOrganizationStaff({
  required OrganizationRepository repository,
}) {
  return ({required String profileId}) async {
    final cleanId = profileId.trim();
    if (cleanId.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "Sélectionne un membre à retirer de l'équipe.",
        ),
      );
    }

    return repository.removeOrganizationStaff(profileId: cleanId);
  };
}
