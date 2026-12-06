import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// docker/nginx.conf sert les trois apps web. Deux pièges :
// - un `location` qui pose un `add_header` perd tous ceux du `server` : chacun
//   doit les répéter, sinon /index.html et /healthz partent sans protection ;
// - `Permissions-Policy` ne doit pas couper le micro, dont la dictée a besoin
//   (plugin `record`, `getUserMedia` sur le web).
void main() {
  // `flutter test` s'exécute dans apps/mobile : la racine du dépôt est à deux niveaux.
  final conf = File('../../docker/nginx.conf').readAsStringSync();

  final header = RegExp(
    r'add_header\s+([A-Za-z-]+)\s+("[^"]*"|[^;"\s]+)(?:\s+always)?\s*;',
  );
  final location = RegExp(r'location\s+([^{]+?)\s*\{([^}]*)\}');

  Map<String, String> headersIn(String text) => {
    for (final m in header.allMatches(text))
      m.group(1)!.toLowerCase(): m.group(2)!,
  };

  final serverHeaders = headersIn(conf.replaceAll(location, ''));

  test('le server pose les quatre en-têtes de sécurité', () {
    expect(
      serverHeaders.keys,
      containsAll([
        'x-content-type-options',
        'x-frame-options',
        'referrer-policy',
        'permissions-policy',
      ]),
    );
  });

  for (final m in location.allMatches(conf)) {
    final own = headersIn(m.group(2)!);
    if (own.isEmpty) continue;
    test('location ${m.group(1)} répète les en-têtes du server', () {
      for (final entry in serverHeaders.entries) {
        expect(
          own[entry.key],
          entry.value,
          reason:
              '`add_header` dans un location efface ceux du server : '
              'répéter ${entry.key}.',
        );
      }
    });
  }

  test('Permissions-Policy laisse le micro à la page, pour la dictée', () {
    final policy = serverHeaders['permissions-policy'] ?? '';
    expect(policy, contains('microphone=(self)'));
    expect(policy, isNot(contains('microphone=()')));
  });
}
