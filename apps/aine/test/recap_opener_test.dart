import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/recap_opener.dart';

/// L'opener de l'app ne lève jamais : un échec se dit par `false`, et la carte
/// du Carnet du mois affiche alors le message du contrôleur.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("sans greffon de plateforme, l'ouverture rend false", () async {
    expect(
      await openRecapInBrowser('https://exemple.test/carnet.pdf'),
      isFalse,
    );
  });

  test('une URL invalide rend false sans lever', () async {
    expect(await openRecapInBrowser('pas une url'), isFalse);
  });
}
