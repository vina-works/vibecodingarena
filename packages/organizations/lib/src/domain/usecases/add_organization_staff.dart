import 'package:vca_shared/vca_shared.dart';

import '../entities/organization_member.dart';
import '../repositories/organization_repository.dart';

typedef AddOrganizationStaff = Future<Result<OrganizationMember>> Function({
  required String email,
});

/// Valide l'e-mail d'un collègue avant de le rattacher à la structure.
AddOrganizationStaff makeAddOrganizationStaff({
  required OrganizationRepository repository,
}) {
  return ({required String email}) async {
    final cleanEmail = email.trim().toLowerCase();
    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (cleanEmail.length > 254 || !emailPattern.hasMatch(cleanEmail)) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "Saisis une adresse e-mail valide pour ajouter un collègue.",
        ),
      );
    }

    return repository.addOrganizationStaff(email: cleanEmail);
  };
}
