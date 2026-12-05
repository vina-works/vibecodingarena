import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Applique les règles de dépendance de AGENTS.md :
/// presentation -> domain <- data, le domain ne connaît personne.
void main() {
  final features = Directory('lib/features')
      .listSync()
      .whereType<Directory>()
      .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last)
      .toList();

  List<(String file, String imp)> importsIn(String dir) {
    final root = Directory(dir);
    if (!root.existsSync()) return [];
    final result = <(String, String)>[];
    for (final f in root.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      for (final line in f.readAsLinesSync()) {
        final m = RegExp("^(?:import|export) '([^']+)'").firstMatch(line);
        if (m != null) result.add((f.path.replaceAll(Platform.pathSeparator, '/'), m.group(1)!));
      }
    }
    return result;
  }

  for (final feature in features) {
    final base = 'lib/features/$feature';

    test('$feature/domain : Dart pur, ne dépend ni de data ni de presentation',
        () {
      for (final (file, imp) in importsIn('$base/domain')) {
        expect(imp, isNot(startsWith('package:flutter')), reason: file);
        expect(imp, isNot(startsWith('package:supabase')), reason: file);
        expect(imp, isNot(contains('/data/')), reason: file);
        expect(imp, isNot(contains('/presentation/')), reason: file);
      }
    });

    test('$feature/data : ne dépend pas de presentation ni des widgets', () {
      for (final (file, imp) in importsIn('$base/data')) {
        expect(imp, isNot(contains('/presentation/')), reason: file);
        expect(imp, isNot(startsWith('package:flutter/material')), reason: file);
        expect(imp, isNot(startsWith('package:flutter/widgets')), reason: file);
      }
    });

    test('$feature/presentation : passe par composition, jamais par data ou Supabase',
        () {
      for (final (file, imp) in importsIn('$base/presentation')) {
        expect(imp, isNot(contains('/data/')), reason: file);
        expect(imp, isNot(startsWith('package:supabase')), reason: file);
      }
    });
  }

  test('entre features : uniquement features/<nom>/index.dart', () {
    for (final feature in features) {
      for (final (file, imp) in importsIn('lib/features/$feature')) {
        final m = RegExp(r'features/([^/]+)/(.+)$').firstMatch(imp);
        if (m == null) continue;
        final other = m.group(1)!;
        if (other == feature) continue;
        expect(m.group(2), 'index.dart', reason: '$file importe $imp');
      }
    }
  });

  test('le code hors features ne passe que par index.dart', () {
    for (final (file, imp) in importsIn('lib')) {
      if (file.startsWith('lib/features/')) continue;
      final m = RegExp(r'features/([^/]+)/(.+)$').firstMatch(imp);
      if (m == null) continue;
      expect(m.group(2), 'index.dart', reason: '$file importe $imp');
    }
  });
}
