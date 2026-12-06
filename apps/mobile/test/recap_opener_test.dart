import 'package:flutter_test/flutter_test.dart';
import 'package:vca_mobile/recap_opener.dart';

void main() {
  test('une URL https valide est transmise avec succès au lanceur', () async {
    final launched = <Uri>[];
    final opened = await openRecapInBrowser(
      'https://storage.test/recap.pdf?token=123',
      launch: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    expect(opened, isTrue);
    expect(launched.single.toString(), 'https://storage.test/recap.pdf?token=123');
  });

  test('une URL http valide est transmise au lanceur', () async {
    final launched = <Uri>[];
    final opened = await openRecapInBrowser(
      'http://storage.test/recap.pdf',
      launch: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    expect(opened, isTrue);
    expect(launched.single.toString(), 'http://storage.test/recap.pdf');
  });

  test('si le lanceur renvoie false, la fonction renvoie false', () async {
    final opened = await openRecapInBrowser(
      'https://storage.test/recap.pdf',
      launch: (_) async => false,
    );

    expect(opened, isFalse);
  });

  test('une exception du lanceur retourne false sans propager', () async {
    final opened = await openRecapInBrowser(
      'https://storage.test/recap.pdf',
      launch: (_) async => throw StateError('échec du lancement'),
    );

    expect(opened, isFalse);
  });

  for (final url in [
    '',
    'not a url',
    'https://',
    'ftp://storage.test/recap.pdf',
    'file:///tmp/recap.pdf',
    'tel:0123456789',
    'mailto:test@example.com',
    'javascript:alert(1)',
  ]) {
    test('l\'URL invalide ou non web "$url" est refusée sans lancement', () async {
      var calls = 0;
      final opened = await openRecapInBrowser(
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
