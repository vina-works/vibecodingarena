import '../../../../shared/result.dart';
import '../entities/profile.dart';
import '../repositories/auth_repository.dart';

typedef GetCurrentProfile = Future<Result<Profile?>> Function();

GetCurrentProfile makeGetCurrentProfile({required AuthRepository repository}) =>
    repository.currentProfile;
