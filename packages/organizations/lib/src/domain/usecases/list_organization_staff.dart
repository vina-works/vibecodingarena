import 'package:vca_shared/vca_shared.dart';

import '../entities/organization_member.dart';
import '../repositories/organization_repository.dart';

typedef ListOrganizationStaff = Future<Result<List<OrganizationMember>>> Function();

ListOrganizationStaff makeListOrganizationStaff({
  required OrganizationRepository repository,
}) {
  return () => repository.listOrganizationStaff();
}
