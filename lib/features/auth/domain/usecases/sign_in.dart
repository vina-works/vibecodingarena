import '../../../../shared/errors.dart';
import '../../../../shared/result.dart';
import '../entities/profile.dart';
import '../repositories/auth_repository.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

typedef SignIn = Future<Result<Profile>> Function({
  required String email,
  required String password,
});

SignIn makeSignIn({required AuthRepository repository}) {
  return ({required String email, required String password}) async {
    final cleanEmail = email.trim();
    if (!_emailPattern.hasMatch(cleanEmail)) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Adresse e-mail invalide.'),
      );
    }
    if (password.isEmpty) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Saisis ton mot de passe.'),
      );
    }
    return repository.signIn(email: cleanEmail, password: password);
  };
}
