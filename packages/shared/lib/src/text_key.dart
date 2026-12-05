/// Minuscules sans accents : « Théâtre » et « theatre » se retrouvent. Espaces,
/// tirets et apostrophes restent : c'est la forme d'une recherche par mot ou d'un tri.
String normalizeForSearch(String text) => text.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

/// La clé de comparaison d'un texte : [normalizeForSearch] sans espaces, tirets ni
/// apostrophes. Deux saisies qui ont la même clé désignent la même chose.
String comparisonKey(String text) => normalizeForSearch(text).replaceAll(_separators, '');

// Une même ville s'écrit « Saint-Étienne » ou « saint etienne », « L'Isle-Adam »
// ou « L’Isle Adam » : espaces, tirets et apostrophes (droite et typographique)
// ne départagent pas deux saisies.
final _separators = RegExp(r"[\s\-'’]+");

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e',
  'ë': 'e', 'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o',
  'õ': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', 'ÿ': 'y', 'ñ': 'n', 'œ': 'oe', 'æ': 'ae',
};
