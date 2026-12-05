import 'package:vca_shared/vca_shared.dart';

/// Bornes des centres d'intérêt (#140). La base ne les impose pas : elles vivent ici.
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
  final key = interestKey(interest);
  if (current.any((i) => interestKey(i) == key)) return Result.err(duplicateInterestError(interest));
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

/// La forme comparée : minuscules, sans accents ni espaces. C'est la clé des
/// suggestions d'activités (`suggestActivities` dans vca_activities) : deux centres
/// d'intérêt distincts ici ne retombent jamais sur le même thème là-bas.
String interestKey(String text) =>
    text.toLowerCase().split('').map((c) => _accents[c] ?? c).join().replaceAll(_spaces, '');

final _spaces = RegExp(r'\s+');

// Copie de la table de vca_activities, qu'une feature n'importe pas (règle 4).
const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e',
  'ë': 'e', 'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o',
  'õ': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', 'ÿ': 'y', 'ñ': 'n', 'œ': 'oe', 'æ': 'ae',
};
