import '../../../../shared/errors.dart';
import '../../../../shared/result.dart';
import '../entities/profile.dart';
import '../repositories/auth_repository.dart';
import '../validation.dart';

typedef SignUp = Future<Result<Profile?>> Function({
  required String email,
  required String password,
  String? displayName,
});

SignUp makeSignUp({required AuthRepository repository}) {
  return ({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final cleanEmail = email.trim();
    if (!isValidEmail(cleanEmail)) return const Result.err(invalidEmail);
    if (password.length < minPasswordLength) {
      return const Result.err(passwordTooShort);
    }
    final cleanName = displayName?.trim();
    if (cleanName != null && cleanName.length > maxDisplayNameLength) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le pseudo ne peut pas dépasser $maxDisplayNameLength caractères.',
        ),
      );
    }
    return repository.signUp(
      email: cleanEmail,
      password: password,
      displayName: (cleanName == null || cleanName.isEmpty) ? null : cleanName,
    );
  };
}
