import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';

Widget _app(Widget enTete, {SimoneThemeMode mode = SimoneThemeMode.clair}) => MaterialApp(
  theme: buildSimoneTheme(mode: mode),
  home: Scaffold(body: Column(children: [enTete])),
);

BoxDecoration _decoration(WidgetTester tester) {
  final boite = tester.widget<DecoratedBox>(
    find.descendant(of: find.byType(SimoneEnTete), matching: find.byType(DecoratedBox)).first,
  );
  return boite.decoration as BoxDecoration;
}

void main() {
  group('polices', () {
    test('le texte courant est en Atkinson Hyperlegible Next, les titres en Garet', () {
      final texte = buildSimoneTheme().textTheme;
      for (final style in [texte.bodyLarge, texte.bodyMedium, texte.labelLarge]) {
        expect(style!.fontFamily, 'packages/vca_dsm/Atkinson Hyperlegible Next');
      }
      for (final style in [texte.headlineMedium, texte.titleLarge]) {
        expect(style!.fontFamily, 'packages/vca_dsm/Garet');
      }
    });

    test('chaque style a un interligne fixe, quelle que soit la police', () {
      final t = buildSimoneTheme(taille: SimoneTaille.senior).textTheme;
      final styles = [
        t.displayLarge,
        t.displayMedium,
        t.displaySmall,
        t.headlineLarge,
        t.headlineMedium,
        t.headlineSmall,
        t.titleLarge,
        t.titleMedium,
        t.titleSmall,
        t.bodyLarge,
        t.bodyMedium,
        t.bodySmall,
        t.labelLarge,
        t.labelMedium,
        t.labelSmall,
      ];
      for (final style in styles) {
        expect(style!.height, isNotNull);
      }
    });
  });

  test('une AppBar est posée sur le papier, pas sur une bande verte', () {
    for (final mode in SimoneThemeMode.values) {
      final theme = buildSimoneTheme(mode: mode);
      expect(theme.appBarTheme.backgroundColor, theme.colorScheme.surface);
      expect(theme.appBarTheme.foregroundColor, theme.colorScheme.onSurface);
      expect(theme.appBarTheme.titleTextStyle!.fontFamily, 'packages/vca_dsm/Garet');
    }
  });

  group('SimoneEnTete', () {
    testWidgets('montre le surtitre puis le titre, annoncé comme un titre', (tester) async {
      await tester.pumpWidget(
        _app(const SimoneEnTete(surtitre: 'Planning de Robert', titre: 'Décembre 2026')),
      );

      expect(find.text('Planning de Robert'), findsOneWidget);
      expect(find.text('Décembre 2026'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Planning de Robert')).dy,
        lessThan(tester.getTopLeft(find.text('Décembre 2026')).dy),
      );
      expect(tester.getSemantics(find.text('Décembre 2026')).flagsCollection.isHeader, isTrue);
      final titre = tester.widget<Text>(find.text('Décembre 2026'));
      expect(titre.style!.fontFamily, 'packages/vca_dsm/Garet');
    });

    testWidgets('par défaut, fond papier et filet du bas', (tester) async {
      await tester.pumpWidget(_app(const SimoneEnTete(titre: 'Équité')));
      final cs = buildSimoneTheme().colorScheme;

      final deco = _decoration(tester);
      expect(deco.color, cs.surface);
      expect((deco.border! as Border).bottom.color, cs.outlineVariant);
      expect((deco.border! as Border).bottom.width, 3);
    });

    for (final mode in SimoneThemeMode.values) {
      testWidgets('${mode.name} : la variante forêt pose le texte sur le vert principal', (
        tester,
      ) async {
        await tester.pumpWidget(
          _app(
            const SimoneEnTete(surtitre: 'Semaine du 7 décembre', titre: 'Accueil', foret: true),
            mode: mode,
          ),
        );
        final cs = buildSimoneTheme(mode: mode).colorScheme;

        expect(_decoration(tester).color, cs.primary);
        expect(tester.widget<Text>(find.text('Accueil')).style!.color, cs.onPrimary);
        expect(tester.widget<Text>(find.text('Semaine du 7 décembre')).style!.color, cs.onPrimary);
      });
    }

    testWidgets('les actions sont à droite du titre et prennent sa couleur', (tester) async {
      await tester.pumpWidget(
        _app(
          SimoneEnTete(
            titre: 'Accueil',
            foret: true,
            actions: [
              IconButton(
                tooltip: 'Se déconnecter',
                onPressed: () {},
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
        ),
      );
      final cs = buildSimoneTheme().colorScheme;

      expect(
        tester.getCenter(find.byTooltip('Se déconnecter')).dx,
        greaterThan(tester.getCenter(find.text('Accueil')).dx),
      );
      final icone = tester.widget<IconTheme>(
        find.ancestor(of: find.byIcon(Icons.logout), matching: find.byType(IconTheme)).first,
      );
      expect(icone.data.color, cs.onPrimary);
    });

    testWidgets('une action désactivée reste visiblement éteinte', (tester) async {
      await tester.pumpWidget(
        _app(
          const SimoneEnTete(
            titre: 'Accueil',
            foret: true,
            actions: [
              IconButton(tooltip: 'Se déconnecter', onPressed: null, icon: Icon(Icons.logout)),
            ],
          ),
        ),
      );
      final cs = buildSimoneTheme().colorScheme;

      final icone = tester.widget<IconTheme>(
        find.ancestor(of: find.byIcon(Icons.logout), matching: find.byType(IconTheme)).first,
      );
      expect(icone.data.color, cs.onPrimary.withValues(alpha: 0.38));
    });

    testWidgets('laisse la place de la barre d\'état du téléphone', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSimoneTheme(),
          home: MediaQuery(
            data: const MediaQueryData(padding: EdgeInsets.only(top: 40)),
            child: const Scaffold(
              body: Column(children: [SimoneEnTete(titre: 'Accueil')]),
            ),
          ),
        ),
      );

      expect(tester.getTopLeft(find.text('Accueil')).dy, greaterThanOrEqualTo(40));
    });
  });
}
