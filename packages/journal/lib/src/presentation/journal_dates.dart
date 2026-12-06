const frenchMonths = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// Jour au format « 5 décembre 2026 ».
String dayMonthYearLabel(DateTime date) =>
    '${date.day} ${frenchMonths[date.month - 1]} ${date.year}';

/// Jour de l'entrée, par exemple « Le 5 décembre 2026 ». La date n'a pas d'heure :
/// on la lit telle quelle, sans conversion de fuseau.
String entryDateLabel(DateTime date) => 'Le ${dayMonthYearLabel(date)}';

/// Date de publication, par exemple « Publiée le 5 décembre 2026 ».
String publicationDateLabel(DateTime date) =>
    'Publiée le ${dayMonthYearLabel(date.toLocal())}';
