import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';

const _entrees = [
  SimoneDestination(
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    label: 'Accueil',
  ),
  SimoneDestination(icon: Icons.calendar_month_outlined, label: 'Planning'),
  SimoneDestination(icon: Icons.groups_outlined, label: 'Cercle'),
  SimoneDestination(icon: Icons.local_activity_outlined, label: 'Activités'),
  SimoneDestination(icon: Icons.balance_outlined, label: 'Équité'),
];

Widget _app({
  int choisi = 0,
  int? centre = 2,
  ValueChanged<int>? onSelected,
  bool sansAnimation = false,
  SimoneTaille taille = SimoneTaille.famille,
  double texte = 1,
}) {
  return MaterialApp(
    theme: buildSimoneTheme(taille: taille),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: sansAnimation,
          textScaler: TextScaler.linear(texte),
        ),
        child: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: SimoneBarre(
            destinations: _entrees,
            selectedIndex: choisi,
            centre: centre,
            onDestinationSelected: onSelected ?? (_) {},
          ),
        ),
      ),
    ),
  );
}

/// Fraction de tour du symbole, de 0 à 1.
double _tour(WidgetTester tester) => tester
    .widget<RotationTransition>(
      find.ancestor(
        of: find.byType(SimoneSymbole),
        matching: find.byType(RotationTransition),
      ),
    )
    .turns
    .value;

void main() {
  testWidgets('chaque entrée montre son libellé et répond au toucher', (
    tester,
  ) async {
    final touches = <int>[];
    await tester.pumpWidget(_app(onSelected: touches.add));
    for (final e in _entrees) {
      expect(find.text(e.label), findsOneWidget);
    }
    await tester.tap(find.text('Activités'));
    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    expect(touches, [3, 2]);
  });

  testWidgets("l'entrée choisie est annoncée comme choisie", (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(choisi: 1));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Planning')),
      isSemantics(
        label: 'Planning',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Accueil')),
      isSemantics(
        label: 'Accueil',
        isButton: true,
        isSelected: false,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets("l'icône choisie remplace l'icône au repos", (tester) async {
    await tester.pumpWidget(_app(choisi: 0));
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    expect(find.byIcon(Icons.home_outlined), findsNothing);
  });

  testWidgets(
    "l'entrée centrale porte le symbole Simone à la place de son icône",
    (tester) async {
      await tester.pumpWidget(_app());
      expect(find.byType(SimoneSymbole), findsOneWidget);
      expect(find.byIcon(Icons.groups_outlined), findsNothing);
      expect(tester.getSize(find.byType(SimoneSymbole)), const Size(60, 60));
      // Le dôme dépasse de 36 px au-dessus de la barre.
      final barre = tester.getSize(find.byType(SimoneBarre));
      expect(barre.height, SimoneTaille.famille.barre + 36);
    },
  );

  testWidgets('sans entrée centrale, ni symbole ni dôme', (tester) async {
    await tester.pumpWidget(_app(centre: null));
    expect(find.byType(SimoneSymbole), findsNothing);
    expect(find.byIcon(Icons.groups_outlined), findsOneWidget);
    expect(
      tester.getSize(find.byType(SimoneBarre)).height,
      SimoneTaille.famille.barre,
    );
  });

  testWidgets('au toucher, le symbole fait un tour de 450 ms', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(SimoneSymbole));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_tour(tester), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 260));
    expect(_tour(tester), 1);
  });

  testWidgets("pas de tour quand le téléphone demande moins d'animations", (
    tester,
  ) async {
    await tester.pumpWidget(_app(sansAnimation: true));
    await tester.tap(find.byType(SimoneSymbole));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_tour(tester), 0);
  });

  for (final taille in [SimoneTaille.famille, SimoneTaille.senior]) {
    testWidgets('cibles et contrastes accessibles (${taille.name})', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(taille: taille, centre: taille == SimoneTaille.famille ? 2 : null),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('le texte agrandi par le téléphone ne déborde pas', (
    tester,
  ) async {
    for (final centre in [2, null]) {
      await tester.pumpWidget(
        _app(taille: SimoneTaille.senior, texte: 2, centre: centre),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
