import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';
import '../repositories/activity_repository.dart';

typedef ListOrganizationActivities = Future<Result<List<Activity>>> Function(
  String organizationId,
);

ListOrganizationActivities makeListOrganizationActivities({
  required ActivityRepository repository,
}) {
  return (String organizationId) => repository.listByOrganization(organizationId);
}
