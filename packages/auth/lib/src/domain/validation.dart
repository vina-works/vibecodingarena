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

/// Un numéro international, après « + » : de 8 à 15 chiffres.
final _internationalPhone = RegExp(r'^\+\d{8,15}$');

/// Un numéro national : un 0, puis 8 ou 9 chiffres. 10 en France ; 9 pour un fixe
/// belge. Le prix de ces fixes : un numéro français à qui il manque un chiffre
/// passe aussi.
final _nationalPhone = RegExp(r'^0\d{8,9}$');

/// Les indicatifs où l'on tape souvent le 0 du numéro national après l'indicatif
/// (« +33 06... ») : ce 0 ne se compose pas et le numéro ne sonnerait pas. Pour
/// eux, on le retire, puis on exige la longueur exacte du numéro sans le 0.
/// France et DOM : 9 chiffres ; Belgique : 8 (fixe) ou 9 (mobile). Ailleurs, on ne
/// touche pas au 0 : il fait partie du numéro en Italie (+39) ou en Côte d'Ivoire.
const _trunkZeroCodes = {
  '262': {9}, // La Réunion, Mayotte
  '590': {9}, // Guadeloupe
  '594': {9}, // Guyane
  '596': {9}, // Martinique
  '33': {9},
  '32': {8, 9},
};

/// Le numéro sans ses espaces, points ni tirets, prêt pour un appel. « 00 » devient
/// « + », pour qu'un numéro n'ait qu'une forme. `null` s'il n'est pas valide.
String? normalizePhone(String phone) {
  var cleaned = phone.trim().replaceAll(RegExp(r'[\s.\-]'), '');
  if (cleaned.startsWith('00')) cleaned = '+${cleaned.substring(2)}';
  if (!cleaned.startsWith('+')) return _nationalPhone.hasMatch(cleaned) ? cleaned : null;
  if (!_internationalPhone.hasMatch(cleaned)) return null;
  for (final MapEntry(key: code, value: lengths) in _trunkZeroCodes.entries) {
    if (!cleaned.startsWith('+$code')) continue;
    var national = cleaned.substring(code.length + 1);
    if (national.startsWith('0')) national = national.substring(1);
    return lengths.contains(national.length) ? '+$code$national' : null;
  }
  return cleaned;
}
