import 'package:vca_shared/vca_shared.dart';

/// Message unique pour un numéro refusé (repris par l'écran).
const invalidPhone = AppError(
  AppErrorCode.validation,
  'Numéro de téléphone invalide. Écris les 10 chiffres, par exemple 06 12 34 56 78.',
);

final _validFrenchPhonePattern = RegExp(r'^0(?:[1-7]|9)\d{8}$');

/// Normalise un numéro français saisi librement.
/// Vide (ou blanc) => Ok(null), ce qui efface le numéro.
/// Accepte les espaces, points, tirets et parenthèses, et les préfixes +33 / 0033.
/// Rend les 10 chiffres commençant par 0, ou `invalidPhone`.
Result<String?> normalizePhone(String input) {
  var cleaned = input.replaceAll(RegExp(r'[\s\u00A0\u202F.\-()]'), '');
  if (cleaned.isEmpty) {
    return const Result.ok(null);
  }

  if (cleaned.startsWith('+33')) {
    cleaned = '0${cleaned.substring(3)}';
  } else if (cleaned.startsWith('0033')) {
    cleaned = '0${cleaned.substring(4)}';
  }

  if (_validFrenchPhonePattern.hasMatch(cleaned)) {
    return Result.ok(cleaned);
  }

  return const Result.err(invalidPhone);
}
