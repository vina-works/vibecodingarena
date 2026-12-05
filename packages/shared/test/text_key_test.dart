import 'package:test/test.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  group('normalizeForSearch', () {
    test('met en minuscules et retire les accents', () {
      expect(normalizeForSearch('Théâtre ÉTÉ'), 'theatre ete');
      expect(normalizeForSearch('Œuvre Ñandú'), 'oeuvre nandu');
    });

    test('garde les espaces, les tirets et les apostrophes', () {
      expect(normalizeForSearch("Saint-Étienne, L’Isle l'Adam"), "saint-etienne, l’isle l'adam");
    });
  });

  group('comparisonKey', () {
    test('ignore la casse, les accents et les espaces', () {
      expect(comparisonKey(' Thé  âtre '), 'theatre');
    });

    test('ignore les tirets et les apostrophes droite et typographique', () {
      expect(comparisonKey('Saint-Étienne'), comparisonKey('saint etienne'));
      expect(comparisonKey("L'Isle-Adam"), 'lisleadam');
      expect(comparisonKey('L’Isle Adam'), 'lisleadam');
    });

    test('un texte fait seulement de séparateurs donne une clé vide', () {
      expect(comparisonKey(" - ' ’ "), isEmpty);
    });
  });
}
