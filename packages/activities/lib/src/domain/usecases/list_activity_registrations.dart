import 'package:vca_shared/vca_shared.dart';

import '../entities/registration_record.dart';
import '../repositories/activity_management_repository.dart';

typedef ListActivityRegistrations = Future<Result<List<RegistrationRecord>>>
    Function(String activityId);

ListActivityRegistrations makeListActivityRegistrations({
  required ActivityManagementRepository repository,
}) {
  return (String activityId) =>
      repository.listRegistrationsForActivity(activityId);
}
