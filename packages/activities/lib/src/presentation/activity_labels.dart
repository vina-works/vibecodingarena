const _months = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août',
    'septembre', 'octobre', 'novembre', 'décembre'];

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

const _weekdays = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];

/// Début en heure locale pour une carte, comme la maquette : « Dimanche 13 décembre, 15 h ».
/// L'année ne s'écrit que si elle n'est pas celle de [now].
String cardDateLabel(DateTime startsAt, DateTime now) {
  final local = startsAt.toLocal();
  final year = local.year == now.toLocal().year ? '' : ' ${local.year}';
  final minutes = local.minute == 0 ? '' : ' ${local.minute.toString().padLeft(2, '0')}';
  return '${_weekdays[local.weekday - 1]} ${local.day} ${_months[local.month - 1]}$year, '
      '${local.hour} h$minutes';
}
