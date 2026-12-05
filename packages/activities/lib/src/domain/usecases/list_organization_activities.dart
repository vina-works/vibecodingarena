import 'package:vca_shared/vca_shared.dart';

import '../entities/managed_activity.dart';
import '../repositories/activity_management_repository.dart';

typedef ListOrganizationActivities = Future<Result<List<ManagedActivity>>>
    Function(String organizationId);

ListOrganizationActivities makeListOrganizationActivities({
  required ActivityManagementRepository repository,
}) {
  return (String organizationId) =>
      repository.listByOrganization(organizationId);
}
