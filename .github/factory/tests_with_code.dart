// Vérifie qu'une PR qui change du code change aussi ses tests (AGENTS.md, « Tests d'abord »).
// Usage, depuis la racine : `dart run .github/factory/tests_with_code.dart <sha de base>`.
// `--self-test` lance les cas ci-dessous sans git.
// Dart pur, sans dépendance : le script tourne avant même `flutter pub get`.
import 'dart:io';

/// Une zone de code et l'endroit où vivent ses tests.
class Zone {
  const Zone(this.code, this.tests);
  final String code;
  final String tests;
}

final _packageOrApp = RegExp(r'^((?:packages|apps)/[^/]+)/lib/.+\.dart$');
final _migration = RegExp(r'^supabase/migrations/.+\.sql$');
final _function = RegExp(r'^(supabase/functions/[^/]+)/.+\.ts$');
final _denoTest = RegExp(r'(_test|\.test)\.ts$');

/// La zone d'un fichier de code, ou null si le fichier n'appelle pas de test.
Zone? zoneOf(String path) {
  final m = _packageOrApp.firstMatch(path);
  if (m != null) return Zone('${m.group(1)}/lib/', '${m.group(1)}/test/');
  if (_migration.hasMatch(path)) return const Zone('supabase/migrations/', 'supabase/tests/');
  // Une Edge Function : ses tests Deno vivent à côté du code, dans le même dossier.
  final f = _function.firstMatch(path);
  if (f != null && !_denoTest.hasMatch(path)) return Zone('${f.group(1)}/', '${f.group(1)}/');
  return null;
}

/// Les zones dont le code change sans aucun test touché. Fonction pure : testable sans git.
/// [changed] associe chaque chemin à son statut git (A, M, D, R...).
List<Zone> missingTests(Map<String, String> changed) {
  final missing = <String, Zone>{};
  for (final entry in changed.entries) {
    // Supprimer du code n'appelle pas de test nouveau.
    if (entry.value.startsWith('D')) continue;
    // Un renommage pur (contenu identique) ne change aucun comportement : exempté par AGENTS.md.
    if (entry.value == 'R100') continue;
    final zone = zoneOf(entry.key);
    if (zone == null) continue;
    final tested = changed.keys.any((p) => p.startsWith(zone.tests) && _isTestOf(zone, p));
    if (!tested) missing[zone.code] = zone;
  }
  return missing.values.toList();
}

/// Pour une fonction, code et tests partagent le dossier : seul un fichier de test compte.
bool _isTestOf(Zone zone, String path) =>
    !zone.code.startsWith('supabase/functions/') || _denoTest.hasMatch(path);

void selfTest() {
  void check(String name, Map<String, String> changed, List<String> expected) {
    final got = missingTests(changed).map((z) => z.code).toList()..sort();
    if (got.join(',') != (expected..sort()).join(',')) {
      stderr.writeln('ÉCHEC $name : attendu $expected, obtenu $got');
      exit(1);
    }
    stdout.writeln('ok $name');
  }

  check('code sans test', {'packages/tasks/lib/src/a.dart': 'M'}, ['packages/tasks/lib/']);
  check('code avec test', {'packages/tasks/lib/src/a.dart': 'M', 'packages/tasks/test/a_test.dart': 'A'}, []);
  check('test d\'un autre package', {'packages/tasks/lib/a.dart': 'A', 'packages/circle/test/b_test.dart': 'M'},
      ['packages/tasks/lib/']);
  check('app sans test', {'apps/mobile/lib/shell.dart': 'M'}, ['apps/mobile/lib/']);
  check('acceptance ne compte pas', {'apps/mobile/lib/shell.dart': 'M', 'apps/mobile/acceptance/x_test.dart': 'M'},
      ['apps/mobile/lib/']);
  check('migration sans pgTAP', {'supabase/migrations/1_x.sql': 'A'}, ['supabase/migrations/']);
  check('migration avec pgTAP', {'supabase/migrations/1_x.sql': 'A', 'supabase/tests/database/x.test.sql': 'A'}, []);
  check('suppression seule', {'packages/tasks/lib/src/old.dart': 'D'}, []);
  check('renommage pur', {'packages/tasks/lib/src/new.dart': 'R100'}, []);
  check('renommage avec changement', {'packages/tasks/lib/src/new.dart': 'R087'}, ['packages/tasks/lib/']);
  check('fonction sans test', {'supabase/functions/extract-items/index.ts': 'A'},
      ['supabase/functions/extract-items/']);
  check('fonction avec _test.ts',
      {'supabase/functions/extract-items/index.ts': 'M', 'supabase/functions/extract-items/index_test.ts': 'M'}, []);
  check('fonction avec .test.ts',
      {'supabase/functions/extract-items/lib/a.ts': 'M', 'supabase/functions/extract-items/a.test.ts': 'A'}, []);
  check("test d'une autre fonction",
      {'supabase/functions/extract-items/index.ts': 'M', 'supabase/functions/other/index_test.ts': 'M'},
      ['supabase/functions/extract-items/']);
  check("fichier non ts d'une fonction", {'supabase/functions/extract-items/deno.json': 'M'}, []);
  check('test de fonction seul', {'supabase/functions/extract-items/index_test.ts': 'M'}, []);
  check('docs et pubspec', {'docs/glossary.md': 'M', 'packages/tasks/pubspec.yaml': 'M'}, []);
}

void main(List<String> args) {
  if (args.contains('--self-test')) return selfTest();
  if (args.length != 1) {
    stderr.writeln('Usage : dart run .github/factory/tests_with_code.dart <sha de base>');
    exit(2);
  }
  final r = Process.runSync('git', ['diff', '--name-status', '${args.first}...HEAD']);
  if (r.exitCode != 0) {
    stderr.writeln('git diff : ${r.stderr}');
    exit(2);
  }
  final changed = <String, String>{};
  for (final line in (r.stdout as String).split('\n')) {
    final parts = line.trim().split('\t');
    if (parts.length < 2) continue;
    // Pour un renommage, git donne l'ancien puis le nouveau chemin : seul le nouveau compte.
    changed[parts.last] = parts.first;
  }
  final missing = missingTests(changed);
  if (missing.isEmpty) {
    stdout.writeln('Chaque zone de code modifiée a des tests modifiés.');
    return;
  }
  for (final z in missing) {
    stdout.writeln('::error::${z.code} change sans test : ajoute ou modifie un test dans ${z.tests}');
  }
  stdout.writeln('AGENTS.md, « Tests d\'abord » : écris le test, vois-le échouer, puis le code.');
  stdout.writeln('Changement sans effet sur le comportement (texte, renommage...) : '
      'un humain pose le label « sans-test » sur la PR.');
  exit(1);
}
