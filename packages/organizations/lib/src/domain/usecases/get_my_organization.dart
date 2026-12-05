import 'package:vca_shared/vca_shared.dart';

import '../entities/organization.dart';
import '../repositories/organization_repository.dart';

typedef GetMyOrganization = Future<Result<Organization?>> Function();

GetMyOrganization makeGetMyOrganization({
  required OrganizationRepository repository,
}) {
  return () => repository.getMyOrganization();
}
