/// Ébauche d'activité extraite du texte brut d'une affiche (OCR).
class OcrActivityDraft {
  const OcrActivityDraft({
    this.title = '',
    this.description = '',
    this.location = '',
    this.theme,
    this.startsAt,
    this.endsAt,
    this.capacity,
  });

  final String title;
  final String description;
  final String location;
  final String? theme;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final int? capacity;
}

const _themeKeywords = <(String, List<String>)>[
  ('Chant', ['chant', 'chorale', 'musique', 'concert', 'chanson']),
  (
    'Sport doux',
    ['sport', 'gym', 'marche', 'yoga', 'tai chi', 'étirement', 'danse'],
  ),
  ('Jeux', ['jeu', 'jeux', 'belote', 'loto', 'scrabble', 'mémoire', 'cartes']),
  ('Sortie', ['sortie', 'balade', 'musée', 'cinéma', 'excursion', 'thé dansant']),
  (
    'Atelier créatif',
    ['peinture', 'aquarelle', 'poterie', 'tricot', 'couture', 'dessin', 'créatif'],
  ),
  (
    'Numérique',
    ['numérique', 'tablette', 'smartphone', 'informatique', 'internet', 'ordinateur'],
  ),
];

/// Analyse un texte issu d'OCR pour pré-remplir une fiche d'activité.
OcrActivityDraft parseActivityFromOcrText(String rawText) {
  final lines = rawText
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  if (lines.isEmpty) {
    return const OcrActivityDraft();
  }

  var title = '';
  var location = '';
  String? explicitTheme;
  int? capacity;
  DateTime? dateOnly;
  (int, int)? startHm;
  (int, int)? endHm;
  final descriptionLines = <String>[];

  final dateFr = RegExp(r'\b(\d{1,2})/(\d{1,2})/(\d{4})\b');
  final dateIso = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b');
  final timeRange = RegExp(
    r'\b(\d{1,2})\s*[h:]\s*(\d{2})?\s*(?:-|à|au|–)\s*(\d{1,2})\s*[h:]\s*(\d{2})?\b',
    caseSensitive: false,
  );
  final singleTime = RegExp(r'\b(\d{1,2})\s*[h:]\s*(\d{2})\b', caseSensitive: false);
  final singleHourOnly = RegExp(r'\b(\d{1,2})\s*h\b', caseSensitive: false);
  final capacityReg = RegExp(r'\b(\d{1,4})\s*places?\b', caseSensitive: false);
  final locationCue = RegExp(
    r'\b(salle|foyer|maison|mairie|ccas|ehpad|parc|gymnase|rue|avenue|place|boulevard)\b',
    caseSensitive: false,
  );

  for (final line in lines) {
    final lower = line.toLowerCase();
    var consumedAsMeta = false;

    if (lower.startsWith('titre :') || lower.startsWith('titre:')) {
      title = line.split(':').skip(1).join(':').trim();
      consumedAsMeta = true;
    } else if (lower.startsWith('lieu :') ||
        lower.startsWith('lieu:') ||
        lower.startsWith('adresse :') ||
        lower.startsWith('adresse:') ||
        lower.startsWith('où :') ||
        lower.startsWith('où:')) {
      location = line.split(':').skip(1).join(':').trim();
      consumedAsMeta = true;
    } else if (lower.startsWith('thème :') ||
        lower.startsWith('thème:') ||
        lower.startsWith('theme :') ||
        lower.startsWith('theme:')) {
      explicitTheme = line.split(':').skip(1).join(':').trim();
      consumedAsMeta = true;
    }

    if (capacity == null) {
      final capMatch = capacityReg.firstMatch(line);
      if (capMatch != null) {
        final parsed = int.tryParse(capMatch.group(1)!);
        if (parsed != null && parsed > 0) {
          capacity = parsed;
          consumedAsMeta = true;
        }
      }
    }

    if (dateOnly == null) {
      final frMatch = dateFr.firstMatch(line);
      if (frMatch != null) {
        final d = int.parse(frMatch.group(1)!);
        final m = int.parse(frMatch.group(2)!);
        final y = int.parse(frMatch.group(3)!);
        if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
          dateOnly = DateTime(y, m, d);
          consumedAsMeta = true;
        }
      } else {
        final isoMatch = dateIso.firstMatch(line);
        if (isoMatch != null) {
          final y = int.parse(isoMatch.group(1)!);
          final m = int.parse(isoMatch.group(2)!);
          final d = int.parse(isoMatch.group(3)!);
          if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
            dateOnly = DateTime(y, m, d);
            consumedAsMeta = true;
          }
        }
      }
    }

    if (startHm == null) {
      final rangeMatch = timeRange.firstMatch(line);
      if (rangeMatch != null) {
        final sh = int.parse(rangeMatch.group(1)!);
        final sm = int.tryParse(rangeMatch.group(2) ?? '0') ?? 0;
        final eh = int.parse(rangeMatch.group(3)!);
        final em = int.tryParse(rangeMatch.group(4) ?? '0') ?? 0;
        if (sh <= 23 && sm <= 59 && eh <= 23 && em <= 59) {
          startHm = (sh, sm);
          endHm = (eh, em);
          consumedAsMeta = true;
        }
      } else {
        final hmMatch = singleTime.firstMatch(line);
        if (hmMatch != null) {
          final sh = int.parse(hmMatch.group(1)!);
          final sm = int.parse(hmMatch.group(2)!);
          if (sh <= 23 && sm <= 59) {
            startHm = (sh, sm);
            consumedAsMeta = true;
          }
        } else {
          final hMatch = singleHourOnly.firstMatch(line);
          if (hMatch != null) {
            final sh = int.parse(hMatch.group(1)!);
            if (sh <= 23) {
              startHm = (sh, 0);
              consumedAsMeta = true;
            }
          }
        }
      }
    }

    if (!consumedAsMeta && location.isEmpty && locationCue.hasMatch(line)) {
      if (title.isNotEmpty) {
        location = line;
        continue;
      }
    }

    if (!consumedAsMeta) {
      if (title.isEmpty) {
        title = line.length > 100 ? line.substring(0, 100).trim() : line;
      } else {
        descriptionLines.add(line);
      }
    }
  }

  DateTime? startsAt;
  DateTime? endsAt;
  if (dateOnly != null) {
    final (sh, sm) = startHm ?? (14, 0);
    startsAt = DateTime(dateOnly.year, dateOnly.month, dateOnly.day, sh, sm);
    if (endHm != null) {
      final (eh, em) = endHm;
      final candidateEnd = DateTime(dateOnly.year, dateOnly.month, dateOnly.day, eh, em);
      endsAt = candidateEnd.isAfter(startsAt)
          ? candidateEnd
          : startsAt.add(const Duration(hours: 2));
    } else {
      endsAt = startsAt.add(const Duration(hours: 2));
    }
  }

  final theme = explicitTheme ?? _inferTheme(rawText);
  return OcrActivityDraft(
    title: title,
    description: descriptionLines.join('\n'),
    location: location,
    theme: theme,
    startsAt: startsAt,
    endsAt: endsAt,
    capacity: capacity,
  );
}

String? _inferTheme(String rawText) {
  final lower = rawText.toLowerCase();
  for (final (themeName, keywords) in _themeKeywords) {
    for (final kw in keywords) {
      if (lower.contains(kw)) {
        return themeName;
      }
    }
  }
  return null;
}
