import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Applique les règles de dépendance de AGENTS.md :
/// presentation -> domain <- data, le domain ne connaît personne.
///
/// Les messages sont écrits pour être lus par un agent : chaque violation dit
/// quoi faire à la place, pas seulement ce qui est interdit.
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
      final file = f.path.replaceAll(Platform.pathSeparator, '/');
      for (final line in f.readAsLinesSync()) {
        final m = RegExp("^(?:import|export) '([^']+)'").firstMatch(line);
        if (m != null) result.add((file, m.group(1)!));
      }
    }
    return result;
  }

  /// Échoue avec un message qui nomme le fichier, l'import fautif et la correction.
  void forbid(
    Iterable<(String, String)> imports,
    bool Function(String imp) isForbidden,
    String fix,
  ) {
    for (final (file, imp) in imports) {
      if (isForbidden(imp)) {
        fail('$file importe "$imp".\nÀ faire à la place : $fix');
      }
    }
  }

  for (final feature in features) {
    final base = 'lib/features/$feature';

    test('$feature/domain : Dart pur', () {
      final imports = importsIn('$base/domain');
      forbid(
        imports,
        (i) => i.startsWith('package:flutter') || i.startsWith('package:supabase'),
        'le domain ne connaît ni Flutter ni Supabase. Déclare une interface '
        'dans domain/repositories/ et laisse data/ l\'implémenter.',
      );
      forbid(
        imports,
        (i) => i.contains('/data/') || i.contains('/presentation/'),
        'le domain ne dépend d\'aucune autre couche. Fais dépendre data/ et '
        'presentation/ du domain, jamais l\'inverse.',
      );
    });

    test('$feature/data : ni presentation ni widgets', () {
      final imports = importsIn('$base/data');
      forbid(
        imports,
        (i) => i.contains('/presentation/'),
        'data/ implémente les contrats du domain et ne connaît pas l\'écran. '
        'Remonte l\'information par un Result retourné au use case.',
      );
      forbid(
        imports,
        (i) =>
            i.startsWith('package:flutter/material') ||
            i.startsWith('package:flutter/widgets'),
        'data/ ne dessine rien. Déplace ce code dans presentation/.',
      );
    });

    test('$feature/presentation : passe par composition, jamais par data', () {
      final imports = importsIn('$base/presentation');
      forbid(
        imports,
        (i) => i.contains('/data/'),
        'presentation/ appelle les use cases exposés par composition.dart. '
        'Ajoute le use case manquant au lieu d\'importer data/.',
      );
      forbid(
        imports,
        (i) => i.startsWith('package:supabase'),
        'presentation/ ne parle pas à Supabase. Passe par un use case et un '
        'repository (voir le skill nouvelle-feature).',
      );
    });
  }

  test('entre features : uniquement features/<nom>/index.dart', () {
    for (final feature in features) {
      for (final (file, imp) in importsIn('lib/features/$feature')) {
        final m = RegExp(r'features/([^/]+)/(.+)$').firstMatch(imp);
        if (m == null || m.group(1) == feature) continue;
        if (m.group(2) != 'index.dart') {
          fail('$file importe "$imp".\nÀ faire à la place : importe '
              'features/${m.group(1)}/index.dart et expose ce qu\'il te faut '
              'dans cet index.');
        }
      }
    }
  });

  test('hors features : uniquement features/<nom>/index.dart', () {
    for (final (file, imp) in importsIn('lib')) {
      if (file.startsWith('lib/features/')) continue;
      final m = RegExp(r'features/([^/]+)/(.+)$').firstMatch(imp);
      if (m == null) continue;
      if (m.group(2) != 'index.dart') {
        fail('$file importe "$imp".\nÀ faire à la place : importe '
            'features/${m.group(1)}/index.dart.');
      }
    }
  });
}
