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
  'Écris un numéro de téléphone valide, par exemple 06 12 34 56 78 ou +33 6 12 34 56 78.',
);

/// Un numéro international : « + » ou « 00 », puis de 8 à 15 chiffres.
final _internationalPhone = RegExp(r'^(\+|00)\d{8,15}$');

/// Un numéro national : un 0, puis 8 ou 9 chiffres (9 en Belgique pour un fixe,
/// 10 en France).
final _nationalPhone = RegExp(r'^0\d{8,9}$');

/// Le 0 du numéro national tapé après l'indicatif français : « +33 06... ». Il ne
/// se compose pas, et le numéro ne sonnerait pas. Seulement pour +33 : en Italie
/// (+39), le 0 se garde.
final _frenchTrunkZero = RegExp(r'^(\+|00)330');

/// Le numéro sans ses espaces, points ni tirets, prêt pour un appel. `null` s'il
/// n'est pas valide.
String? normalizePhone(String phone) {
  final cleaned = phone
      .trim()
      .replaceAll(RegExp(r'[\s.\-]'), '')
      .replaceFirstMapped(_frenchTrunkZero, (m) => '${m[1]}33');
  if (_internationalPhone.hasMatch(cleaned) || _nationalPhone.hasMatch(cleaned)) return cleaned;
  return null;
}
