import 'package:vca_shared/vca_shared.dart';

import '../entities/registration_record.dart';
import '../repositories/activity_management_repository.dart';

typedef ListMyRegistrations = Future<Result<List<RegistrationRecord>>>
    Function();

ListMyRegistrations makeListMyRegistrations({
  required ActivityManagementRepository repository,
}) {
  return () => repository.listMyRegistrations();
}
