const _months = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août',
    'septembre', 'octobre', 'novembre', 'décembre'];

/// Début en heure locale, par exemple « le 9 décembre 2026 à 14 h 30 ».
/// Écrit à la main pour ne pas ajouter de dépendance au package.
String startsAtLabel(DateTime startsAt) {
  final local = startsAt.toLocal();
  final minutes = local.minute.toString().padLeft(2, '0');
  return 'le ${local.day} ${_months[local.month - 1]} ${local.year} à ${local.hour} h $minutes';
}

/// « 1 place », « 12 places », « places non communiquées » quand la source n'en donne pas.
String capacityLabel(int? capacity) => switch (capacity) {
      null => 'places non communiquées',
      > 1 => '$capacity places',
      _ => '$capacity place',
    };

/// « aucune photo », « 1 photo », « 3 photos ».
String photoCountLabel(int count) => switch (count) {
      0 => 'aucune photo',
      1 => '1 photo',
      _ => '$count photos',
    };

/// Texte alternatif d'une photo, par exemple « Photo 2 sur 5 de Loto du club ».
String photoLabel(String activityTitle, int index, int count) =>
    'Photo ${index + 1} sur $count de $activityTitle';
