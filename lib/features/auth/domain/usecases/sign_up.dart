import '../../../../shared/errors.dart';
import '../../../../shared/result.dart';
import '../entities/profile.dart';
import '../repositories/auth_repository.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
const minPasswordLength = 8;
const maxDisplayNameLength = 60;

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
    if (!_emailPattern.hasMatch(cleanEmail)) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Adresse e-mail invalide.'),
      );
    }
    if (password.length < minPasswordLength) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le mot de passe doit faire au moins $minPasswordLength caractères.',
        ),
      );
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
