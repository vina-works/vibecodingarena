import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Applique les règles de dépendance de AGENTS.md sur tout le monorepo :
// presentation -> domain <- data, le domain ne connaît personne.
//
// Disposition vérifiée :
//   apps/<app>/lib                      front ends
//   packages/shared/lib                 noyau en Dart pur
//   packages/<feature>/lib/src/{domain,data,presentation}
//   packages/<feature>/lib/vca_<feature>.dart   API publique
//
// Les messages sont écrits pour être lus par un agent : chaque violation dit
// quoi faire à la place, pas seulement ce qui est interdit.
void main() {
  // `flutter test` s'exécute dans apps/mobile : la racine du dépôt est à deux niveaux.
  final repo = Directory('../..');
  final packagesDir = Directory('${repo.path}/packages');
  final appsDir = Directory('${repo.path}/apps');

  String nameOf(Directory d) =>
      d.uri.pathSegments.where((s) => s.isNotEmpty).last;

  List<String> subdirs(Directory d) => d.existsSync()
      ? (d.listSync().whereType<Directory>().map(nameOf).toList()..sort())
      : [];

  final features = subdirs(packagesDir).where((n) => n != 'shared').toList();
  final apps = subdirs(appsDir);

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

  /// `package:vca_x/src/...` : le coeur d'un package, interdit depuis l'extérieur.
  final deepImport = RegExp(r'^package:vca_([a-z_]+)/src/');

  test('il y a au moins une app et une feature', () {
    expect(apps, isNotEmpty, reason: 'apps/ doit contenir un front end.');
    expect(features, isNotEmpty, reason: 'packages/ doit contenir une feature.');
  });

  test('shared : Dart pur, ne connaît aucune feature', () {
    final imports = importsIn('${packagesDir.path}/shared/lib');
    forbid(
      imports,
      (i) => i.startsWith('package:flutter') || i.startsWith('package:supabase'),
      'packages/shared reste en Dart pur. Place le code qui dépend de Flutter '
      'ou de Supabase dans la feature qui en a besoin.',
    );
    forbid(
      imports,
      (i) => i.startsWith('package:vca_') && !i.startsWith('package:vca_shared'),
      'shared ne dépend d\'aucune feature. Si deux features partagent du code, '
      'monte-le dans packages/shared ; sinon duplique-le.',
    );
  });

  test('dsm : le design system ne connaît aucune feature', () {
    forbid(
      importsIn('${packagesDir.path}/dsm/lib'),
      (i) => i.startsWith('package:vca_') || i.startsWith('package:supabase'),
      'packages/dsm ne porte que le thème (couleurs, tailles, styles). Un '
      'écran avec des données va dans sa feature, qui lit le thème par '
      'Theme.of(context).',
    );
  });

  for (final feature in features) {
    final base = '${packagesDir.path}/$feature/lib';
    final self = 'vca_$feature';

    test('$feature : expose son API publique lib/$self.dart', () {
      expect(
        File('$base/$self.dart').existsSync(),
        isTrue,
        reason: 'Crée packages/$feature/lib/$self.dart : c\'est le seul '
            'fichier que les apps et les autres features ont le droit d\'importer.',
      );
    });

    test('$feature/domain : Dart pur', () {
      final imports = importsIn('$base/src/domain');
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
      forbid(
        imports,
        (i) => i.startsWith('package:vca_') && !i.startsWith('package:vca_shared'),
        'le domain ne dépend que de vca_shared. Une règle commune à deux '
        'features va dans packages/shared.',
      );
    });

    test('$feature/data : ni presentation ni widgets', () {
      final imports = importsIn('$base/src/data');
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
      final imports = importsIn('$base/src/presentation');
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

    test('$feature : n\'importe les autres features que par leur API publique', () {
      forbid(
        importsIn(base),
        (i) {
          final m = deepImport.firstMatch(i);
          return m != null && 'vca_${m.group(1)}' != self;
        },
        'importe seulement package:vca_<feature>/vca_<feature>.dart et expose '
        'dans ce fichier ce qu\'il te faut.',
      );
    });
  }

  for (final app in apps) {
    test('apps/$app : n\'importe les packages que par leur API publique', () {
      forbid(
        importsIn('${appsDir.path}/$app/lib'),
        (i) => deepImport.hasMatch(i),
        'importe package:vca_<nom>/vca_<nom>.dart. Si un symbole manque, '
        'exporte-le depuis ce fichier.',
      );
    });

    test('apps/$app : ne connaît pas data/ ni domain/ d\'une feature', () {
      forbid(
        importsIn('${appsDir.path}/$app/lib'),
        (i) => i.contains('/data/') || i.contains('/domain/'),
        'une app compose les features via leur API publique : elle ne touche '
        'pas à leurs couches internes.',
      );
    });
  }
}
