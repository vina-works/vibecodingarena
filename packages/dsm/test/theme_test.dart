import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';

/// Contraste WCAG entre deux couleurs opaques (1 à 21).
double contraste(Color a, Color b) {
  double lum(Color c) {
    double canal(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b);
  }

  final (x, y) = (lum(a), lum(b));
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  group('couleurs', () {
    for (final mode in SimoneThemeMode.values) {
      final cs = mode.colorScheme;
      // Le mode contraste élevé vise le niveau AAA (7:1), les autres AA (4,5:1).
      final seuil = mode == SimoneThemeMode.contraste ? 7.0 : 4.5;
      final paires = {
        'texte sur fond': (cs.onSurface, cs.surface),
        'texte sur carte': (cs.onSurface, cs.surfaceContainerLowest),
        'bouton principal': (cs.onPrimary, cs.primary),
        'onglet choisi': (cs.onSecondaryContainer, cs.secondaryContainer),
        'bouton Je m\'en occupe': (cs.onTertiary, cs.tertiary),
        'erreur': (cs.onError, cs.error),
        'conteneur principal': (cs.onPrimaryContainer, cs.primaryContainer),
      };
      for (final MapEntry(key: nom, value: (avant, fond)) in paires.entries) {
        test('${mode.name} : $nom lisible (≥ $seuil:1)', () {
          expect(contraste(avant, fond), greaterThanOrEqualTo(seuil));
        });
      }

      test('${mode.name} : statuts lisibles sur leur fond', () {
        final c = buildSimoneTheme(mode: mode).extension<SimoneCouleurs>()!;
        expect(
          contraste(c.statutPersonne, c.statutPersonneFond),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contraste(c.statutAttente, c.statutAttenteFond),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contraste(c.statutOk, c.statutOkFond),
          greaterThanOrEqualTo(4.5),
        );
      });
    }

    test('le thème porte les couleurs du mode demandé', () {
      final sombre = buildSimoneTheme(mode: SimoneThemeMode.sombre);
      expect(sombre.colorScheme, simoneSombre);
      expect(sombre.brightness, Brightness.dark);
      expect(sombre.extension<SimoneCouleurs>(), SimoneCouleurs.sombre);
    });

    test('sept couleurs d\'aidant, la 8e reprend la 1re', () {
      const c = SimoneCouleurs.clair;
      expect(c.aidants.toSet(), hasLength(7));
      expect(c.aidant(8), c.aidant(1));
    });
  });

  group('tailles', () {
    final attendu = {
      SimoneTaille.famille: (56.0, 20.0),
      SimoneTaille.senior: (84.0, 26.0),
      SimoneTaille.grand: (96.0, 32.0),
      SimoneTaille.partenaire: (48.0, 16.0),
    };
    for (final MapEntry(key: taille, value: (cible, corps))
        in attendu.entries) {
      testWidgets('${taille.name} : boutons de $cible px, texte de $corps px', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSimoneTheme(taille: taille),
            home: Scaffold(
              body: Column(
                children: [
                  FilledButton(onPressed: () {}, child: const Text('Oui')),
                  OutlinedButton(onPressed: () {}, child: const Text('Non')),
                  const Text('Robert a mangé.'),
                ],
              ),
            ),
          ),
        );
        expect(
          tester.getSize(find.byType(FilledButton)).height,
          greaterThanOrEqualTo(cible),
        );
        expect(
          tester.getSize(find.byType(OutlinedButton)).height,
          greaterThanOrEqualTo(cible),
        );
        final style = DefaultTextStyle.of(
          tester.element(find.text('Robert a mangé.')),
        ).style;
        expect(style.fontSize, corps);
      });
    }
  });

  group('formulaires et titres', () {
    test('titleLarge utilise la police de titre Garet pour les cartes', () {
      final theme = buildSimoneTheme(taille: SimoneTaille.famille);
      expect(theme.textTheme.titleLarge?.fontFamily, contains('Garet'));
      expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w800);
    });

    test('inputDecorationTheme définit les bordures erreur et la marge interne', () {
      final theme = buildSimoneTheme(taille: SimoneTaille.famille);
      final input = theme.inputDecorationTheme;
      expect(input.border, isA<OutlineInputBorder>());
      expect(input.errorBorder, isA<OutlineInputBorder>());
      expect(input.focusedErrorBorder, isA<OutlineInputBorder>());
      expect(input.contentPadding, isNotNull);
    });
  });
}
