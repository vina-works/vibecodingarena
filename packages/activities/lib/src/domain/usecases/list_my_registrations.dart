import 'package:vca_shared/vca_shared.dart';

import '../entities/registration.dart';
import '../repositories/activity_repository.dart';

typedef ListMyRegistrations = Future<Result<List<Registration>>> Function();

ListMyRegistrations makeListMyRegistrations({
  required ActivityRepository repository,
}) {
  return () => repository.listMyRegistrations();
}
