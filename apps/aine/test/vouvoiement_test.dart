import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/elder_auth_texts.dart';
import 'package:vca_auth/vca_auth.dart';

// Un texte que lit un aîné se dit à « vous » (AGENTS.md). Ce garde-fou lit les
// littéraux de texte du code de l'app Aîné et des fichiers de packages que
// seule elle affiche, et refuse les marques de tutoiement les plus courantes :
// pronoms, possessifs et quelques impératifs. Il ne prouve pas l'absence de
// tutoiement : une phrase tutoyée sans l'un de ces mots passe. Les commentaires
// et les docstrings restent au tutoiement et ne sont jamais lus.

/// Fichiers de packages que seule l'app Aîné affiche. Un écran partagé avec
/// les aidants n'y figure pas : il reste au tutoiement.
const _elderOnlyPackageFiles = [
  '../../packages/activities/lib/src/presentation/proposal_panel.dart',
  '../../packages/activities/lib/src/data/repositories/supabase_proposal_repository.dart',
  '../../packages/activities/lib/src/domain/usecases/answer_proposal.dart',
  '../../packages/activities/lib/src/domain/usecases/load_proposal.dart',
  '../../packages/activities/lib/src/domain/usecases/list_today_agenda.dart',
  '../../packages/activities/lib/src/presentation/upcoming_visits_card.dart',
  '../../packages/activities/lib/src/domain/usecases/cancel_visit.dart',
  '../../packages/activities/lib/src/data/repositories/supabase_visit_cancellation_repository.dart',
  '../../packages/activities/lib/src/domain/usecases/list_recent_visits.dart',
  '../../packages/activities/lib/src/data/repositories/supabase_agenda_repository.dart',
  '../../packages/journal/lib/src/presentation/elder_journal_page.dart',
  '../../packages/journal/lib/src/data/repositories/supabase_elder_journal_repository.dart',
  '../../packages/journal/lib/src/domain/usecases/load_elder_journal.dart',
];

final _tutoiement = RegExp(
  r"\b(?:tu|toi|te|ton|ta|tes|t['’]|réessaie|reconnecte|essaie|patiente|"
  r'vérifie|saisis|choisis|compose|appelle|repose|prends|attends|contacte|'
  r'regarde)\b',
  caseSensitive: false,
);

/// Le contenu de chaque littéral de texte du source Dart, sans les commentaires.
List<String> stringLiterals(String source) {
  final literals = <String>[];
  var i = 0;
  while (i < source.length) {
    final c = source[i];
    if (source.startsWith('//', i)) {
      final end = source.indexOf('\n', i);
      i = end == -1 ? source.length : end;
    } else if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      i = end == -1 ? source.length : end + 2;
    } else if (c == "'" || c == '"') {
      final buffer = StringBuffer();
      i++;
      while (i < source.length && source[i] != c && source[i] != '\n') {
        if (source[i] == r'\' && i + 1 < source.length) {
          buffer.write(source[i + 1]);
          i += 2;
        } else {
          buffer.write(source[i]);
          i++;
        }
      }
      literals.add(buffer.toString());
      i++;
    } else {
      i++;
    }
  }
  return literals;
}

List<String> tutoiementIn(String source) => [
  for (final literal in stringLiterals(source))
    if (_tutoiement.hasMatch(literal)) literal,
];

void main() {
  group('le détecteur', () {
    test('repère un pronom, un possessif et un impératif tutoyés', () {
      expect(tutoiementIn("const a = 'Ton compte est prêt.';"), hasLength(1));
      expect(tutoiementIn('const a = "Tu appelles Jeanne";'), hasLength(1));
      expect(tutoiementIn("const a = 'Repose-toi bien.';"), hasLength(1));
      expect(
        tutoiementIn("const a = 'Réessaie dans un instant.';"),
        hasLength(1),
      );
      expect(tutoiementIn(r"const a = 'Pour t\'appeler';"), hasLength(1));
    });

    test(
      'laisse passer le vouvoiement, les commentaires et les mots voisins',
      () {
        expect(
          tutoiementIn("const a = 'Votre compte est prêt. Réessayez.';"),
          isEmpty,
        );
        expect(
          tutoiementIn('// Ton commentaire reste au tutoiement\nconst a = 1;'),
          isEmpty,
        );
        expect(tutoiementIn("/// Ta docstring\nconst a = 'Texte';"), isEmpty);
        expect(
          tutoiementIn("const a = 'Atelier de peinture, test, état';"),
          isEmpty,
        );
      },
    );
  });

  test("aucun texte de l'app Aîné ne tutoie", () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    final offenders = <String>[
      for (final file in files)
        for (final text in tutoiementIn(file.readAsStringSync()))
          '${file.path} : $text',
    ];
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test(
    "aucun texte des écrans de packages que seule l'app Aîné affiche ne tutoie",
    () {
      final offenders = <String>[];
      for (final path in _elderOnlyPackageFiles) {
        final file = File(path);
        expect(
          file.existsSync(),
          isTrue,
          reason: '$path a été déplacé : mettre la liste à jour',
        );
        for (final text in tutoiementIn(file.readAsStringSync())) {
          offenders.add('$path : $text');
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    },
  );

  group("les phrases de connexion de l'app Aîné", () {
    // Chaque champ listé est comparé à son tutoiement : un champ copié tel quel
    // saute ici. Un champ que le package ajoute plus tard ne figure pas dans
    // cette liste : c'est le constructeur de `AuthTexts` (tous les champs sont
    // obligatoires) qui casse la compilation de `elderAuthTexts`.
    const tutoiement = AuthTexts.tutoiement;
    final pairs = <String, (String, String)>{
      'passwordRequired': (
        elderAuthTexts.passwordRequired,
        tutoiement.passwordRequired,
      ),
      'confirmEmailFirst': (
        elderAuthTexts.confirmEmailFirst,
        tutoiement.confirmEmailFirst,
      ),
      'signInFailed': (elderAuthTexts.signInFailed, tutoiement.signInFailed),
      'unexpectedError': (
        elderAuthTexts.unexpectedError,
        tutoiement.unexpectedError,
      ),
      'tooManyRequests': (
        elderAuthTexts.tooManyRequests,
        tutoiement.tooManyRequests,
      ),
      'samePassword': (elderAuthTexts.samePassword, tutoiement.samePassword),
      'recoverySessionExpired': (
        elderAuthTexts.recoverySessionExpired,
        tutoiement.recoverySessionExpired,
      ),
      'linkFailed': (elderAuthTexts.linkFailed, tutoiement.linkFailed),
      'forgotPrompt': (elderAuthTexts.forgotPrompt, tutoiement.forgotPrompt),
      'accountCreated': (
        elderAuthTexts.accountCreated,
        tutoiement.accountCreated,
      ),
    };

    test('aucune ne reprend le tutoiement et aucune ne le contient', () {
      for (final MapEntry(key: field, value: (elder, tu)) in pairs.entries) {
        expect(elder, isNot(tu), reason: '$field est resté au tutoiement');
        expect(
          _tutoiement.hasMatch(elder),
          isFalse,
          reason: '$field tutoie encore : $elder',
        );
      }
    });

    test('main.dart branche ce jeu de phrases sur la composition', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(
        main,
        matches(
          RegExp(r'composeAuth\([^;]*texts:\s*elderAuthTexts', dotAll: true),
        ),
      );
    });
  });
}
