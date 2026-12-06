import '../entities/csv_activity_row.dart';
import 'activity_validation.dart';

/// Analyse un texte CSV (séparateur `;` ou `,`) contenant un programme
/// d'activités pour une mairie, un CCAS ou une association.
///
/// Format attendu des colonnes :
/// `titre;theme;debut;fin;lieu;places;description;plain_pied;accompagnant`
/// (`description`, `plain_pied` et `accompagnant` sont facultatives).
CsvParseResult parseActivitiesCsv(String rawCsv) {
  final normalized = rawCsv.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final rawLines = normalized.split('\n');

  final nonEmpty = <(int, String)>[];
  for (var i = 0; i < rawLines.length; i++) {
    final trimmed = rawLines[i].trim();
    if (trimmed.isNotEmpty) {
      nonEmpty.add((i + 1, rawLines[i]));
    }
  }

  if (nonEmpty.isEmpty) {
    return const CsvParseResult(
      validRows: [],
      errors: [
        CsvActivityError(
          lineNumber: 1,
          message: 'Colle ou choisis un fichier CSV non vide.',
        ),
      ],
    );
  }

  final separator = _detectSeparator(nonEmpty.first.$2);
  final validRows = <CsvActivityRow>[];
  final errors = <CsvActivityError>[];

  for (var idx = 0; idx < nonEmpty.length; idx++) {
    final (lineNumber, line) = nonEmpty[idx];
    final cells = _splitCsvLine(line, separator);
    if (idx == 0 && _isHeaderRow(cells)) {
      continue;
    }

    if (cells.length < 6) {
      errors.add(
        CsvActivityError(
          lineNumber: lineNumber,
          message:
              'Ligne $lineNumber : au moins 6 colonnes attendues (titre, thème, début, fin, lieu, places).',
        ),
      );
      continue;
    }

    final title = cells[0].trim();
    final theme = cells[1].trim();
    final startsAt = _parseDateTime(cells[2].trim());
    final endsAt = _parseDateTime(cells[3].trim());
    final location = cells[4].trim();
    final capacity = int.tryParse(cells[5].trim());
    final description = cells.length > 6 ? cells[6].trim() : '';
    final stepFree =
        cells.length > 7 ? _parseBool(cells[7].trim(), fallback: false) : false;
    final companionWelcome =
        cells.length > 8 ? _parseBool(cells[8].trim(), fallback: true) : true;

    if (startsAt == null || endsAt == null) {
      errors.add(
        CsvActivityError(
          lineNumber: lineNumber,
          message:
              'Ligne $lineNumber : date invalide (format attendu JJ/MM/AAAA HH:MM ou AAAA-MM-JJ HH:MM).',
        ),
      );
      continue;
    }
    if (capacity == null) {
      errors.add(
        CsvActivityError(
          lineNumber: lineNumber,
          message: 'Ligne $lineNumber : nombre de places invalide.',
        ),
      );
      continue;
    }

    final check = validateActivityFields(
      title: title,
      description: description,
      startsAt: startsAt,
      endsAt: endsAt,
      location: location,
      capacity: capacity,
      theme: theme,
    );

    check.when(
      ok: (fields) {
        validRows.add(
          CsvActivityRow(
            lineNumber: lineNumber,
            title: fields.title,
            theme: fields.theme,
            startsAt: startsAt,
            endsAt: endsAt,
            location: fields.location,
            capacity: capacity,
            description: fields.description,
            stepFree: stepFree,
            companionWelcome: companionWelcome,
          ),
        );
      },
      err: (e) {
        errors.add(
          CsvActivityError(
            lineNumber: lineNumber,
            message: 'Ligne $lineNumber : ${e.message}',
          ),
        );
      },
    );
  }

  return CsvParseResult(validRows: validRows, errors: errors);
}

String _detectSeparator(String firstLine) {
  final semicolons = ';'.allMatches(firstLine).length;
  final commas = ','.allMatches(firstLine).length;
  return semicolons >= commas ? ';' : ',';
}

bool _isHeaderRow(List<String> cells) {
  if (cells.isEmpty) return false;
  final first = cells.first.trim().toLowerCase();
  return first == 'titre' || first == 'title';
}

List<String> _splitCsvLine(String line, String separator) {
  final out = <String>[];
  final buf = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
        buf.write('"');
        i++;
      } else {
        inQuotes = !inQuotes;
      }
      continue;
    }
    if (ch == separator && !inQuotes) {
      out.add(buf.toString());
      buf.clear();
      continue;
    }
    buf.write(ch);
  }
  out.add(buf.toString());
  return out;
}

DateTime? _parseDateTime(String raw) {
  if (raw.isEmpty) return null;
  final normalizedIso = raw.contains(' ') ? raw.replaceFirst(' ', 'T') : raw;
  final iso = DateTime.tryParse(normalizedIso);
  if (iso != null) return iso;

  final fr = RegExp(
    r'^(\d{1,2})/(\d{1,2})/(\d{4})[ T](\d{1,2})[h:](\d{2})$',
  ).firstMatch(raw);
  if (fr == null) return null;

  final day = int.parse(fr.group(1)!);
  final month = int.parse(fr.group(2)!);
  final year = int.parse(fr.group(3)!);
  final hour = int.parse(fr.group(4)!);
  final minute = int.parse(fr.group(5)!);
  if (month < 1 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59) {
    return null;
  }
  return DateTime(year, month, day, hour, minute);
}

bool _parseBool(String raw, {required bool fallback}) {
  final lower = raw.toLowerCase();
  if (lower == 'oui' || lower == 'true' || lower == '1' || lower == 'vrai') {
    return true;
  }
  if (lower == 'non' || lower == 'false' || lower == '0' || lower == 'faux') {
    return false;
  }
  return fallback;
}
