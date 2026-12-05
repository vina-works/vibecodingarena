import 'package:vca_shared/vca_shared.dart';

import '../entities/organization.dart';

abstract interface class OrganizationRepository {
  Future<Result<Organization?>> getMyOrganization();

  Future<Result<Organization>> saveMyOrganization({
    required String name,
    required OrganizationType type,
    required String address,
  });
}
