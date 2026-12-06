import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_organization_repository.dart';
import 'domain/repositories/organization_repository.dart';
import 'domain/usecases/add_organization_staff.dart';
import 'domain/usecases/get_my_organization.dart';
import 'domain/usecases/list_organization_staff.dart';
import 'domain/usecases/remove_organization_staff.dart';
import 'domain/usecases/save_my_organization.dart';

/// Seul fichier de la feature qui connaît les use cases ET la data.
class OrganizationsUseCases {
  const OrganizationsUseCases({
    required this.getMyOrganization,
    required this.saveMyOrganization,
    required this.listOrganizationStaff,
    required this.addOrganizationStaff,
    required this.removeOrganizationStaff,
  });

  final GetMyOrganization getMyOrganization;
  final SaveMyOrganization saveMyOrganization;
  final ListOrganizationStaff listOrganizationStaff;
  final AddOrganizationStaff addOrganizationStaff;
  final RemoveOrganizationStaff removeOrganizationStaff;

  factory OrganizationsUseCases.fromRepository(
    OrganizationRepository repository,
  ) =>
      OrganizationsUseCases(
        getMyOrganization: makeGetMyOrganization(repository: repository),
        saveMyOrganization: makeSaveMyOrganization(repository: repository),
        listOrganizationStaff:
            makeListOrganizationStaff(repository: repository),
        addOrganizationStaff: makeAddOrganizationStaff(repository: repository),
        removeOrganizationStaff:
            makeRemoveOrganizationStaff(repository: repository),
      );
}

OrganizationsUseCases composeOrganizations(SupabaseClient client) =>
    OrganizationsUseCases.fromRepository(
      SupabaseOrganizationRepository(client),
    );
