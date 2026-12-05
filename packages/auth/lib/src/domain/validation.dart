import 'package:vca_shared/vca_shared.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

const minPasswordLength = 8;
const maxDisplayNameLength = 60;

const invalidEmail = AppError(AppErrorCode.validation, 'Adresse e-mail invalide.');

const passwordTooShort = AppError(
  AppErrorCode.validation,
  'Le mot de passe doit faire au moins $minPasswordLength caractères.',
);

bool isValidEmail(String email) => _emailPattern.hasMatch(email);
