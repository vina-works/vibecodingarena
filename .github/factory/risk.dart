// Classe une PR en low, medium ou high d'après son diff et .github/factory/risk.yml.
// Usage, depuis la racine : `dart run .github/factory/risk.dart <sha de base>`.
// Sortie : une ligne `risk=<niveau>`, puis une ligne par raison (`- ...`).
// Dart pur, sans dépendance : le script tourne avant même `flutter pub get`.
import 'dart:io';

const levels = ['low', 'medium', 'high'];

final _declaration = RegExp(
  r'^\s*((abstract|final|sealed|base|interface)\s+)*(class|mixin|enum|typedef|extension)\b'
  r'|^\s*[A-Za-z_][\w<>?,\s\[\]]*\s+[A-Za-z_]\w*\s*\('
  r'|^\s*export\s',
);
final _controlFlow = RegExp(r'^\s*(if|for|while|switch|return|catch|await|else)\b');
final _networkImport = RegExp(r'''^\s*import\s+['"]package:(supabase|supabase_flutter|http|dio)/''');

class Rules {
  Rules(this.highPaths, this.lowMax, this.mediumMax);
  final List<RegExp> highPaths;
  final int lowMax;
  final int mediumMax;

  /// Lecture volontairement simple de risk.yml : une liste et deux entiers.
  factory Rules.parse(String yaml) {
    final paths = <RegExp>[];
    var low = 200, medium = 500;
    var inPaths = false;
    for (final line in yaml.split('\n')) {
      if (line.startsWith('high_paths:')) {
        inPaths = true;
        continue;
      }
      final item = RegExp(r'^\s+-\s+"(.+)"').firstMatch(line);
      if (inPaths && item != null) {
        paths.add(globToRegExp(item.group(1)!));
        continue;
      }
      if (line.isNotEmpty && !line.startsWith(' ') && !line.startsWith('#')) inPaths = false;
      final n = RegExp(r'^\s+(low|medium)_max_lines:\s*(\d+)').firstMatch(line);
      if (n != null) {
        if (n.group(1) == 'low') low = int.parse(n.group(2)!);
        if (n.group(1) == 'medium') medium = int.parse(n.group(2)!);
      }
    }
    return Rules(paths, low, medium);
  }
}

RegExp globToRegExp(String glob) {
  final b = StringBuffer('^');
  for (var i = 0; i < glob.length; i++) {
    final c = glob[i];
    if (c == '*' && i + 1 < glob.length && glob[i + 1] == '*') {
      b.write('.*');
      i++;
      if (i + 1 < glob.length && glob[i + 1] == '/') i++;
    } else if (c == '*') {
      b.write('[^/]*');
    } else {
      b.write(RegExp.escape(c));
    }
  }
  return RegExp('$b\$');
}

class Change {
  Change(this.status, this.path, {this.removed = const [], this.added = const []});
  final String status; // A, M, D, R
  final String path;
  final List<String> removed;
  final List<String> added;
}

bool isGenerated(String p) =>
    p.endsWith('pubspec.lock') || RegExp(r'/(linux|macos|windows)/flutter/|/Flutter/Generated').hasMatch(p);
bool isTestOrDoc(String p) =>
    p.contains('/test/') || p.endsWith('_test.dart') || p.startsWith('supabase/tests/') ||
    p.startsWith('docs/') || p.endsWith('.md');
bool isPublicApi(String p) => RegExp(r'^packages/[^/]+/lib/vca_[^/]+\.dart$').hasMatch(p);

bool removesDeclaration(Change c) =>
    c.removed.any((l) => !_controlFlow.hasMatch(l) && _declaration.hasMatch(l));

/// Le niveau et ses raisons. Fonction pure : testable sans git.
(String, List<String>) classify(List<Change> changes, int lines, Rules rules) {
  var level = 0;
  final reasons = <String>[];
  void raise(int to, String why) {
    if (to > level) level = to;
    if (to > 0) reasons.add(why);
  }

  for (final c in changes) {
    final p = c.path;
    if (c.status == 'D' || c.status == 'R') {
      raise(2, '$p : fichier supprimé ou renommé');
    } else if (rules.highPaths.any((r) => r.hasMatch(p))) {
      raise(2, '$p : chemin toujours high (risk.yml)');
    } else if (p.endsWith('pubspec.yaml')) {
      raise(2, '$p : dépendances modifiées');
    } else if (isGenerated(p) || isTestOrDoc(p)) {
      continue;
    } else if (p.contains('/domain/') || isPublicApi(p)) {
      if (c.status == 'A') continue;
      if (removesDeclaration(c)) {
        raise(2, '$p : déclaration publique retirée ou modifiée');
      } else if (c.removed.isNotEmpty) {
        raise(1, '$p : corps modifié, signatures inchangées');
      }
    } else if (p.contains('/data/')) {
      raise(1, '$p : implémentation data modifiée');
    } else if (p.contains('/presentation/')) {
      if (c.added.any(_networkImport.hasMatch)) raise(1, '$p : nouvel import réseau en presentation');
    } else {
      raise(1, '$p : hors des règles connues, niveau medium par prudence');
    }
  }

  if (lines > rules.mediumMax) {
    raise(2, '$lines lignes : au-delà de ${rules.mediumMax}, il fallait découper');
  } else if (lines > rules.lowMax) {
    raise(1, '$lines lignes : au-delà de ${rules.lowMax}');
  }
  if (reasons.isEmpty) reasons.add('changement additif ou limité aux tests, docs et presentation');
  return (levels[level], reasons);
}

String git(List<String> args) {
  final r = Process.runSync('git', args);
  if (r.exitCode != 0) {
    stderr.writeln('git ${args.join(' ')} : ${r.stderr}');
    exit(2);
  }
  return r.stdout as String;
}

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('Usage : dart run .github/factory/risk.dart <sha de base>');
    exit(64);
  }
  final range = '${args.first}...HEAD';
  final rules = Rules.parse(File('.github/factory/risk.yml').readAsStringSync());

  final changes = <Change>[];
  for (final line in git(['diff', '--name-status', '-M', range]).split('\n')) {
    if (line.trim().isEmpty) continue;
    final parts = line.split('\t');
    final status = parts.first[0];
    final path = parts.last;
    final diff = status == 'M' || status == 'A' ? git(['diff', '-U0', range, '--', path]).split('\n') : <String>[];
    changes.add(Change(
      status,
      path,
      removed: [for (final l in diff) if (l.startsWith('-') && !l.startsWith('---')) l.substring(1)],
      added: [for (final l in diff) if (l.startsWith('+') && !l.startsWith('+++')) l.substring(1)],
    ));
  }

  var lines = 0;
  for (final line in git(['diff', '--numstat', range]).split('\n')) {
    final parts = line.split('\t');
    if (parts.length < 3 || isGenerated(parts[2])) continue;
    lines += (int.tryParse(parts[0]) ?? 0) + (int.tryParse(parts[1]) ?? 0);
  }

  final (level, reasons) = classify(changes, lines, rules);
  stdout.writeln('risk=$level');
  for (final r in reasons) {
    stdout.writeln('- $r');
  }
}
