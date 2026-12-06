// Les parties pures de tool/e2e.dart : choix des fichiers et commande lancée.
// Le script vit à la racine, hors de tout package testé ; ce fichier le garde sous
// `dart run tool/check.dart` sans lancer ni Chrome ni le réseau.
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/e2e.dart' as e2e;

void main() {
  group('discoverTargets', () {
    test('garde les *_test.dart du dossier, triés, sans les aides de support/', () {
      expect(
        e2e.discoverTargets([
          r'integration_test\tasks_test.dart',
          'integration_test/smoke_test.dart',
          'integration_test/support/finders.dart',
          'integration_test/support/helpers_test.dart',
          'integration_test/README.md',
          'integration_test/circle.dart',
        ]),
        ['integration_test/smoke_test.dart', 'integration_test/tasks_test.dart'],
      );
    });
  });

  group('normalizeTarget', () {
    test('accepte un chemin depuis la racine, depuis apps/mobile ou un nom seul', () {
      expect(e2e.normalizeTarget('apps/mobile/integration_test/smoke_test.dart'), 'integration_test/smoke_test.dart');
      expect(e2e.normalizeTarget(r'apps\mobile\integration_test\smoke_test.dart'), 'integration_test/smoke_test.dart');
      expect(e2e.normalizeTarget('integration_test/smoke_test.dart'), 'integration_test/smoke_test.dart');
      expect(e2e.normalizeTarget('smoke_test.dart'), 'integration_test/smoke_test.dart');
    });

    test('refuse ce qui n\'est pas un scénario e2e', () {
      expect(e2e.normalizeTarget('integration_test/support/finders.dart'), isNull);
      expect(e2e.normalizeTarget('test/shell_test.dart'), isNull);
      expect(e2e.normalizeTarget('smoke.dart'), isNull);
    });
  });

  group('parseArgs', () {
    test('lit --config et les fichiers, dans n\'importe quel ordre', () {
      final args = e2e.parseArgs(['smoke_test.dart', '--config=config/autre.json']);
      expect(args.config, 'config/autre.json');
      expect(args.files, ['smoke_test.dart']);
    });

    test('sans option, vise config/e2e.json et tous les fichiers', () {
      final args = e2e.parseArgs([]);
      expect(args.config, 'config/e2e.json');
      expect(args.files, isEmpty);
    });

    test('refuse une option inconnue', () {
      expect(() => e2e.parseArgs(['--headless']), throwsFormatException);
    });
  });

  group('driveArgs', () {
    test('construit la commande flutter drive, config en chemin absolu', () {
      expect(e2e.driveArgs('integration_test/smoke_test.dart', '/depot/config/e2e.json'), [
        'drive',
        '-d',
        'web-server',
        '--browser-name=chrome',
        '--browser-dimension=375,812',
        '--driver=test_driver/integration_test.dart',
        '--target=integration_test/smoke_test.dart',
        '--dart-define-from-file=/depot/config/e2e.json',
      ]);
    });
  });

  group('summary', () {
    test('liste les verts et les rouges', () {
      final text = e2e.summary({'integration_test/a_test.dart': true, 'integration_test/b_test.dart': false});
      expect(text, contains('Verts (1) : integration_test/a_test.dart'));
      expect(text, contains('Rouges (1) : integration_test/b_test.dart'));
    });
  });
}
