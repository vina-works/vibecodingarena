import 'package:vca_shared/vca_shared.dart';

import '../entities/organization.dart';
import '../entities/organization_member.dart';

abstract interface class OrganizationRepository {
  Future<Result<Organization?>> getMyOrganization();

  Future<Result<Organization>> saveMyOrganization({
    required String name,
    required OrganizationType type,
    required String address,
  });

  Future<Result<List<OrganizationMember>>> listOrganizationStaff();

  Future<Result<OrganizationMember>> addOrganizationStaff({
    required String email,
  });

  Future<Result<void>> removeOrganizationStaff({
    required String profileId,
  });
}
