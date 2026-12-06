/// Ligne valide issue d'un import CSV d'activités.
class CsvActivityRow {
  const CsvActivityRow({
    required this.lineNumber,
    required this.title,
    required this.theme,
    required this.startsAt,
    required this.endsAt,
    required this.location,
    required this.capacity,
    required this.description,
    required this.stepFree,
    required this.companionWelcome,
  });

  final int lineNumber;
  final String title;
  final String theme;
  final DateTime startsAt;
  final DateTime endsAt;
  final String location;
  final int capacity;
  final String description;
  final bool stepFree;
  final bool companionWelcome;
}

/// Erreur de lecture ou de validation sur une ligne CSV.
class CsvActivityError {
  const CsvActivityError({
    required this.lineNumber,
    required this.message,
  });

  final int lineNumber;
  final String message;
}

/// Résultat d'analyse d'un programme CSV.
class CsvParseResult {
  const CsvParseResult({
    required this.validRows,
    required this.errors,
  });

  final List<CsvActivityRow> validRows;
  final List<CsvActivityError> errors;
}
