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

const invalidPhone = AppError(
  AppErrorCode.validation,
  'Écris un numéro de téléphone valide, par exemple 06 12 34 56 78.',
);

/// De 6 à 15 chiffres (la limite internationale), un « + » facultatif devant.
final _phonePattern = RegExp(r'^\+?\d{6,15}$');

/// Le numéro sans ses espaces, points ni tirets, prêt pour un appel. `null` s'il
/// n'est pas valide.
String? normalizePhone(String phone) {
  final cleaned = phone.trim().replaceAll(RegExp(r'[\s.\-]'), '');
  return _phonePattern.hasMatch(cleaned) ? cleaned : null;
}
