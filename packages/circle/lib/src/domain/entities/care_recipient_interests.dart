import 'package:vca_shared/vca_shared.dart';

/// Bornes des centres d'intérêt (#140). La base les impose aussi, par
/// `care_recipient_interests_check` (#145, complétée en #168 pour les espaces
/// Unicode) : ces constantes restent ici pour que l'app refuse avant d'écrire,
/// avec un message qui parle à l'aidant.
const careRecipientInterestMaxLength = 60;
const careRecipientInterestsMaxCount = 20;

const emptyInterestError = AppError(AppErrorCode.validation, "Écris un centre d'intérêt.");

const interestTooLongError = AppError(
  AppErrorCode.validation,
  "Un centre d'intérêt fait $careRecipientInterestMaxLength caractères au plus.",
);

const tooManyInterestsError = AppError(
  AppErrorCode.validation,
  "Ton proche a $careRecipientInterestsMaxCount centres d'intérêt au plus.",
);

AppError duplicateInterestError(String interest) =>
    AppError(AppErrorCode.validation, '« $interest » est déjà dans la liste.');

/// Ajoute [raw] aux centres d'intérêt [current], sans espaces autour. Refuse un
/// texte vide ou trop long, un doublon et un centre d'intérêt de trop.
Result<List<String>> addCareRecipientInterest(List<String> current, String raw) {
  final interest = raw.trim();
  if (interest.isEmpty) return const Result.err(emptyInterestError);
  // Postgres compte les caractères comme `runes`, pas comme `length` (UTF-16).
  if (interest.runes.length > careRecipientInterestMaxLength) return const Result.err(interestTooLongError);
  // Même clé que le thème des suggestions d'activités (`suggestActivities` dans
  // vca_activities) : deux centres d'intérêt distincts ici n'y retombent jamais sur le même thème.
  final key = comparisonKey(interest);
  // Une saisie faite seulement de séparateurs n'a pas de clé, donc pas de sens à retenir ;
  // les suggestions d'activités ne sauraient pas la lire.
  if (key.isEmpty) return const Result.err(emptyInterestError);
  if (current.any((i) => comparisonKey(i) == key)) return Result.err(duplicateInterestError(interest));
  if (current.length >= careRecipientInterestsMaxCount) return const Result.err(tooManyInterestsError);
  return Result.ok([...current, interest]);
}

/// Les centres d'intérêt prêts à enregistrer : chacun passe par [addCareRecipientInterest],
/// dans l'ordre. La première erreur arrête tout.
Result<List<String>> normalizeCareRecipientInterests(List<String> raw) {
  var clean = <String>[];
  for (final interest in raw) {
    switch (addCareRecipientInterest(clean, interest)) {
      case Ok(:final value):
        clean = value;
      case Err(:final error):
        return Result.err(error);
    }
  }
  return Result.ok(clean);
}
