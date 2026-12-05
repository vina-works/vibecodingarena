import 'package:vca_shared/vca_shared.dart';
import '../repositories/auth_repository.dart';
import '../validation.dart';

typedef RequestPasswordReset = Future<Result<void>> Function(String email);

RequestPasswordReset makeRequestPasswordReset({
  required AuthRepository repository,
}) {
  return (String email) async {
    final cleanEmail = email.trim();
    if (!isValidEmail(cleanEmail)) return const Result.err(invalidEmail);
    return repository.requestPasswordReset(cleanEmail);
  };
}
