/// Entités métier du Carnet du mois (PDF mensuel partagé).
library;

const _frenchMonths = <String>[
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

final _periodMonthRegex = RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$');

/// Indique si [value] respecte le format `AAAA-MM` attendu par la base.
bool isValidPeriodMonth(String value) => _periodMonthRegex.hasMatch(value);

/// Calcule le mois précédent au format `AAAA-MM` (UTC).
String previousPeriodMonth([DateTime? now]) {
  final ref = (now ?? DateTime.now()).toUtc();
  if (ref.month == 1) {
    return '${ref.year - 1}-12';
  }
  return '${ref.year}-${(ref.month - 1).toString().padLeft(2, '0')}';
}

/// Retourne une liste des [count] derniers mois au format `AAAA-MM`, du plus
/// récent (mois courant) au plus ancien.
List<String> recentPeriodMonths({DateTime? now, int count = 12}) {
  final ref = (now ?? DateTime.now()).toUtc();
  final months = <String>[];
  var year = ref.year;
  var month = ref.month;
  for (var i = 0; i < count; i++) {
    months.add('$year-${month.toString().padLeft(2, '0')}');
    month--;
    if (month == 0) {
      month = 12;
      year--;
    }
  }
  return months;
}

/// Formate un mois `AAAA-MM` en libellé français lisible (ex. `novembre 2026`).
String formatFrenchPeriodMonth(String periodMonth) {
  if (!isValidPeriodMonth(periodMonth)) return periodMonth;
  final parts = periodMonth.split('-');
  final monthIndex = int.parse(parts[1]) - 1;
  return '${_frenchMonths[monthIndex]} ${parts[0]}';
}

/// Résident hébergé dans un EHPAD pour la consultation des Carnets du mois.
class RecapResident {
  const RecapResident({
    required this.id,
    required this.fullName,
    this.photoPath,
    this.photoUrl,
  });

  final String id;
  final String fullName;
  final String? photoPath;
  final String? photoUrl;
}

/// Compteurs synthétiques enregistrés dans `monthly_recaps.summary_stats`.
class RecapSummaryStats {
  const RecapSummaryStats({
    this.activitiesCount = 0,
    this.attendedCount = 0,
    this.photosCount = 0,
    this.journalEntriesCount = 0,
    this.tasksDoneCount = 0,
    this.tasksTotalCount = 0,
    this.circleMembersCount = 0,
    this.topThemes = const [],
  });

  final int activitiesCount;
  final int attendedCount;
  final int photosCount;
  final int journalEntriesCount;
  final int tasksDoneCount;
  final int tasksTotalCount;
  final int circleMembersCount;
  final List<String> topThemes;
}

/// Un Carnet du mois généré et stocké dans Supabase Storage.
class MonthlyRecap {
  const MonthlyRecap({
    required this.id,
    required this.careRecipientId,
    required this.periodMonth,
    required this.storagePath,
    required this.title,
    required this.summaryStats,
    required this.generatedAt,
  });

  final String id;
  final String careRecipientId;
  final String periodMonth;
  final String storagePath;
  final String title;
  final RecapSummaryStats summaryStats;
  final DateTime generatedAt;

  /// Libellé français du mois couvert (ex. `novembre 2026`).
  String get periodLabel => formatFrenchPeriodMonth(periodMonth);
}

int _readInt(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  return 0;
}

/// Construit un [MonthlyRecap] à partir d'une ligne JSON Supabase.
MonthlyRecap monthlyRecapFromRow(Map<String, dynamic> row) {
  final rawStats = row['summary_stats'];
  final statsMap = rawStats is Map
      ? Map<String, dynamic>.from(rawStats)
      : const <String, dynamic>{};
  final rawThemes = statsMap['top_themes'];
  final topThemes = rawThemes is List
      ? rawThemes.whereType<String>().toList(growable: false)
      : const <String>[];

  final rawDate = row['generated_at'];
  final generatedAt = rawDate is String
      ? (DateTime.tryParse(rawDate)?.toUtc() ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
      : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  return MonthlyRecap(
    id: row['id'] as String,
    careRecipientId: row['care_recipient_id'] as String,
    periodMonth: row['period_month'] as String,
    storagePath: row['storage_path'] as String,
    title: row['title'] as String,
    summaryStats: RecapSummaryStats(
      activitiesCount: _readInt(statsMap, 'activities_count'),
      attendedCount: _readInt(statsMap, 'attended_count'),
      photosCount: _readInt(statsMap, 'photos_count'),
      journalEntriesCount: _readInt(statsMap, 'journal_entries_count'),
      tasksDoneCount: _readInt(statsMap, 'tasks_done_count'),
      tasksTotalCount: _readInt(statsMap, 'tasks_total_count'),
      circleMembersCount: _readInt(statsMap, 'circle_members_count'),
      topThemes: topThemes,
    ),
    generatedAt: generatedAt,
  );
}
