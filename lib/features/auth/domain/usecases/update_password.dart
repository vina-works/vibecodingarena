import '../../../../shared/errors.dart';
import '../../../../shared/result.dart';
import '../repositories/auth_repository.dart';
import '../validation.dart';

typedef UpdatePassword = Future<Result<void>> Function({
  required String password,
  required String confirmation,
});

UpdatePassword makeUpdatePassword({required AuthRepository repository}) {
  return ({required String password, required String confirmation}) async {
    if (password.length < minPasswordLength) {
      return const Result.err(passwordTooShort);
    }
    if (password != confirmation) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Les deux mots de passe ne sont pas identiques.',
        ),
      );
    }
    return repository.updatePassword(password);
  };
}
