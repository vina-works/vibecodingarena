import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_organization_repository.dart';
import 'domain/repositories/organization_repository.dart';
import 'domain/usecases/get_my_organization.dart';
import 'domain/usecases/save_my_organization.dart';

/// Seul fichier de la feature qui connaît les use cases ET la data.
class OrganizationsUseCases {
  const OrganizationsUseCases({
    required this.getMyOrganization,
    required this.saveMyOrganization,
  });

  final GetMyOrganization getMyOrganization;
  final SaveMyOrganization saveMyOrganization;

  factory OrganizationsUseCases.fromRepository(
    OrganizationRepository repository,
  ) =>
      OrganizationsUseCases(
        getMyOrganization: makeGetMyOrganization(repository: repository),
        saveMyOrganization: makeSaveMyOrganization(repository: repository),
      );
}

OrganizationsUseCases composeOrganizations(SupabaseClient client) =>
    OrganizationsUseCases.fromRepository(
      SupabaseOrganizationRepository(client),
    );
