import 'package:vca_shared/vca_shared.dart';
import '../auth_texts.dart';
import '../entities/profile.dart';
import '../repositories/auth_repository.dart';
import '../validation.dart';

typedef SignIn = Future<Result<Profile>> Function({
  required String email,
  required String password,
});

SignIn makeSignIn({
  required AuthRepository repository,
  AuthTexts texts = AuthTexts.tutoiement,
}) {
  return ({required String email, required String password}) async {
    final cleanEmail = email.trim();
    if (!isValidEmail(cleanEmail)) return const Result.err(invalidEmail);
    if (password.isEmpty) {
      return Result.err(
        AppError(AppErrorCode.validation, texts.passwordRequired),
      );
    }
    return repository.signIn(email: cleanEmail, password: password);
  };
}
