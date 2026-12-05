import 'package:vca_shared/vca_shared.dart';
import '../repositories/auth_repository.dart';

typedef SignOut = Future<Result<void>> Function();

SignOut makeSignOut({required AuthRepository repository}) => repository.signOut;
