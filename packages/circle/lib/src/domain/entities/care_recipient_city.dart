import 'package:vca_shared/vca_shared.dart';

/// Longueurs de la ville, les mêmes que la contrainte de `care_recipients.city`.
const careRecipientCityMinLength = 2;
const careRecipientCityMaxLength = 100;

const cityLengthError = AppError(
  AppErrorCode.validation,
  'La ville de ton proche fait entre $careRecipientCityMinLength et $careRecipientCityMaxLength caractères.',
);

/// La ville prête à enregistrer : sans espaces autour, et `null` si le champ est
/// vide, car la ville est facultative et vider le champ l'efface.
Result<String?> normalizeCareRecipientCity(String? raw) {
  final city = raw?.trim() ?? '';
  if (city.isEmpty) return const Result.ok(null);
  // Postgres compte les caractères comme `runes`, pas comme `length` (UTF-16).
  final length = city.runes.length;
  if (length < careRecipientCityMinLength || length > careRecipientCityMaxLength) {
    return const Result.err(cityLengthError);
  }
  return Result.ok(city);
}
