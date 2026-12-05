import 'package:vca_shared/vca_shared.dart';

import '../entities/organization.dart';
import '../repositories/organization_repository.dart';

typedef SaveMyOrganization = Future<Result<Organization>> Function({
  required String name,
  required OrganizationType type,
  required String address,
});

SaveMyOrganization makeSaveMyOrganization({
  required OrganizationRepository repository,
}) {
  return ({
    required String name,
    required OrganizationType type,
    required String address,
  }) async {
    final cleanName = name.trim();
    final cleanAddress = address.trim();

    if (cleanName.length < 2 || cleanName.length > 120) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le nom de la structure doit faire entre 2 et 120 caractères.',
        ),
      );
    }

    if (cleanAddress.length < 2 || cleanAddress.length > 200) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "L'adresse doit faire entre 2 et 200 caractères.",
        ),
      );
    }

    return repository.saveMyOrganization(
      name: cleanName,
      type: type,
      address: cleanAddress,
    );
  };
}
