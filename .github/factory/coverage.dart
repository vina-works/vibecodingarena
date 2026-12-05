// Couverture des lignes modifiées par une PR. Lancé par la CI depuis la racine :
// `dart run .github/factory/coverage.dart <base>`, où <base> est la tête de main.
//
// Mesure seulement les lignes ajoutées ou modifiées dans `lib/` des packages et des apps,
// pas la couverture globale : on juge ce que la PR apporte, pas l'existant.
// Écrit un résumé en markdown sur la sortie et échoue sous le seuil.
import 'dart:io';

/// Part minimale des lignes modifiées exécutables qui doivent être couvertes par un test.
const threshold = 70;

/// Fichiers qu'aucun test unitaire ne peut couvrir : démarrage de l'app.
bool _excluded(String path) => path.endsWith('/lib/main.dart') || path.endsWith('.g.dart');

String _git(List<String> args) {
  final r = Process.runSync('git', args);
  if (r.exitCode != 0) {
    stderr.writeln('git ${args.join(' ')} : ${r.stderr}');
    exit(2);
  }
  return r.stdout as String;
}

/// Lignes ajoutées par la PR, fichier par fichier (numéros dans la version de la PR).
Map<String, Set<int>> _changedLines(String base) {
  final range = '$base...HEAD';
  final files = _git(['diff', '--name-only', '--diff-filter=AMR', range, '--', '*.dart'])
      .split('\n')
      .where((f) => RegExp(r'^(packages|apps)/[^/]+/lib/').hasMatch(f) && !_excluded(f));
  final result = <String, Set<int>>{};
  final hunk = RegExp(r'^@@ -\S+ \+(\d+)(?:,(\d+))? @@');
  for (final f in files) {
    final lines = <int>{};
    for (final l in _git(['diff', '-U0', range, '--', f]).split('\n')) {
      final m = hunk.firstMatch(l);
      if (m == null) continue;
      final start = int.parse(m.group(1)!);
      final count = int.parse(m.group(2) ?? '1');
      for (var i = 0; i < count; i++) {
        lines.add(start + i);
      }
    }
    if (lines.isNotEmpty) result[f] = lines;
  }
  return result;
}

/// Lit un lcov.info : chemin relatif au package -> (ligne -> nombre de passages).
Map<String, Map<int, int>> _readLcov(File lcov) {
  final result = <String, Map<int, int>>{};
  Map<int, int>? current;
  for (final l in lcov.readAsLinesSync()) {
    if (l.startsWith('SF:')) {
      var path = l.substring(3).replaceAll('\\', '/');
      final i = path.indexOf('lib/');
      path = i >= 0 ? path.substring(i) : path;
      current = result.putIfAbsent(path, () => {});
    } else if (l.startsWith('DA:') && current != null) {
      final parts = l.substring(3).split(',');
      current[int.parse(parts[0])] = int.parse(parts[1]);
    }
  }
  return result;
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage : dart run .github/factory/coverage.dart <base>');
    exit(2);
  }
  final changed = _changedLines(args.first);
  final out = StringBuffer('## Couverture des lignes modifiées\n\n');
  if (changed.isEmpty) {
    out.writeln('Aucune ligne modifiée dans `lib/` : rien à mesurer.');
    stdout.write(out);
    return;
  }

  // Un package par dossier touché, ses tests lancés une seule fois.
  final byPackage = <String, List<String>>{};
  for (final f in changed.keys) {
    final pkg = f.split('/').take(2).join('/');
    byPackage.putIfAbsent(pkg, () => []).add(f);
  }

  var total = 0, covered = 0;
  final rows = <String>[];
  final missing = <String>[];
  for (final entry in byPackage.entries) {
    final pkg = entry.key;
    final pubspec = File('$pkg/pubspec.yaml');
    final pure = !pubspec.readAsStringSync().contains('flutter:');
    if (pure || !Directory('$pkg/test').existsSync()) {
      // Le noyau en Dart pur n'a pas de couverture via `flutter test` : signalé, pas compté.
      rows.add('| `$pkg` | non mesuré (${pure ? 'Dart pur' : 'pas de dossier test'}) | |');
      continue;
    }
    final r = Process.runSync('flutter', ['test', '--coverage'], workingDirectory: pkg, runInShell: true);
    final lcovFile = File('$pkg/coverage/lcov.info');
    if (r.exitCode != 0 || !lcovFile.existsSync()) {
      rows.add('| `$pkg` | tests en échec, couverture non mesurée | |');
      continue;
    }
    final lcov = _readLcov(lcovFile);
    var pTotal = 0, pCovered = 0;
    for (final f in entry.value) {
      final rel = f.substring(pkg.length + 1);
      final hits = lcov[rel] ?? const {};
      final notCovered = <int>[];
      for (final line in changed[f]!) {
        final h = hits[line];
        if (h == null) continue; // ligne non exécutable : commentaire, accolade, déclaration
        pTotal++;
        if (h > 0) {
          pCovered++;
        } else {
          notCovered.add(line);
        }
      }
      // Un fichier modifié qu'aucun test ne charge n'apparaît pas dans lcov.info.
      if (!lcov.containsKey(rel)) missing.add('`$f` : aucun test ne charge ce fichier');
      if (notCovered.isNotEmpty) {
        notCovered.sort();
        missing.add('`$f` : lignes ${notCovered.take(15).join(', ')}${notCovered.length > 15 ? '…' : ''}');
      }
    }
    total += pTotal;
    covered += pCovered;
    final pct = pTotal == 0 ? '-' : '${(100 * pCovered / pTotal).round()} %';
    rows.add('| `$pkg` | $pCovered / $pTotal | $pct |');
  }

  final pct = total == 0 ? 100 : (100 * covered / total).round();
  out
    ..writeln('| Package | Lignes couvertes | Part |')
    ..writeln('|---|---|---|')
    ..writeln(rows.join('\n'))
    ..writeln()
    ..writeln('**Total : $covered / $total lignes exécutables modifiées couvertes, soit $pct %.** '
        'Seuil : $threshold %.');
  if (missing.isNotEmpty) {
    out
      ..writeln('\nÀ couvrir :\n')
      ..writeln(missing.map((m) => '- $m').join('\n'));
  }
  stdout.write(out);
  if (total > 0 && pct < threshold) {
    stderr.writeln('\nCouverture des lignes modifiées sous le seuil : $pct % < $threshold %. '
        'Ajoute des tests sur les lignes listées ci-dessus.');
    exit(1);
  }
}
