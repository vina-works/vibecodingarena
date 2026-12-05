import 'package:vca_shared/vca_shared.dart';

import '../entities/registration.dart';
import '../repositories/activity_repository.dart';

typedef ListActivityRegistrations = Future<Result<List<Registration>>> Function(
  String activityId,
);

ListActivityRegistrations makeListActivityRegistrations({
  required ActivityRepository repository,
}) {
  return (String activityId) =>
      repository.listRegistrationsForActivity(activityId);
}
