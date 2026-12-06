import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/open_recap_url.dart';

void main() {
  test('une adresse https est lancée telle quelle', () async {
    final launched = <Uri>[];
    final opened = await openRecapUrl(
      'https://signed.example.test/proche-1/2026-11.pdf?token=abc',
      launch: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    expect(opened, isTrue);
    expect(
      launched.single.toString(),
      startsWith('https://signed.example.test/'),
    );
    expect(launched.single.queryParameters['token'], 'abc');
  });

  test('un refus du téléphone rend false', () async {
    final opened = await openRecapUrl(
      'https://signed.example.test/a.pdf',
      launch: (_) async => false,
    );
    expect(opened, isFalse);
  });

  test(
    'une exception du téléphone rend false au lieu de se propager',
    () async {
      final opened = await openRecapUrl(
        'https://signed.example.test/a.pdf',
        launch: (_) async => throw StateError('pas de navigateur'),
      );
      expect(opened, isFalse);
    },
  );

  for (final url in ['tel:0612345678', 'file:///etc/passwd', 'a.pdf', '']) {
    test('« $url » n\'est pas une adresse web : rien n\'est lancé', () async {
      var calls = 0;
      final opened = await openRecapUrl(
        url,
        launch: (_) async {
          calls++;
          return true;
        },
      );
      expect(opened, isFalse);
      expect(calls, 0);
    });
  }
}
