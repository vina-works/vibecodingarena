// Les aides de la suite e2e (integration_test/support/) qui se vérifient sans réseau :
// le préfixe des données créées, les périmètres de recherche, l'attente bornée et
// le contrôle des textes en français. Elles vivent hors de test/ ; ce fichier les
// garde sous `dart run tool/check.dart`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';

import '../integration_test/support/checks.dart';
import '../integration_test/support/cleanup.dart';
import '../integration_test/support/finders.dart';

Widget _page(Widget body) => MaterialApp(home: Scaffold(body: body));

Widget _section(String title, {VoidCallback? onEdit}) => Column(
      children: [
        Text(title),
        TextButton(onPressed: onEdit ?? () {}, child: const Text('Modifier')),
      ],
    );

/// Affiche « Chargé » après [delay], comme un écran qui attend le réseau.
class _Delayed extends StatefulWidget {
  const _Delayed(this.delay);
  final Duration delay;

  @override
  State<_Delayed> createState() => _DelayedState();
}

class _DelayedState extends State<_Delayed> {
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.delay, () {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  Widget build(BuildContext context) => _loaded
      ? const Text('Chargé')
      // Tourne sans fin : pumpAndSettle n'en sortirait jamais.
      : const CircularProgressIndicator();
}

void main() {
  group('runPrefix', () {
    test('donne e2e-, la date à la seconde sur 14 chiffres, puis un tiret', () {
      expect(runPrefix(now: DateTime(2026, 1, 2, 3, 4, 5)), 'e2e-20260102030405-');
      expect(runPrefix(now: DateTime(2030, 12, 31, 23, 59, 58)), 'e2e-20301231235958-');
    });

    test('sans date, prend l\'heure courante au même format', () {
      expect(runPrefix(), matches(RegExp(r'^e2e-\d{14}-$')));
    });

    test('le préfixe est celui que balaie sweepE2eTasks', () {
      expect(runPrefix().startsWith(e2eTitlePrefix), isTrue);
    });
  });

  group('frenchTextIssues', () {
    test('laisse passer un texte propre, chiffres, tiret court et apostrophes compris', () {
      expect(frenchTextIssues(['Bonjour', '12 h 30', 'Lille \u2013 Roubaix', "Aujourd'hui", '#3 *']), isEmpty);
    });

    test('relève le tiret cadratin, le point médian et un emoji', () {
      expect(
        frenchTextIssues(['Un \u2014 deux', 'aidant\u00B7e', 'Bravo \u{1F389}', 'Rien à dire']),
        hasLength(3),
      );
    });
  });

  group('expectCleanFrenchText', () {
    testWidgets('passe sur un écran propre', (tester) async {
      await tester.pumpWidget(_page(const Column(children: [Text('Mes proches'), Icon(Icons.add)])));
      expectCleanFrenchText(tester);
    });

    testWidgets('ignore les RichText, ceux que dessinent les icônes', (tester) async {
      await tester.pumpWidget(_page(RichText(text: const TextSpan(text: '\u{2728}'))));
      expectCleanFrenchText(tester);
    });

    testWidgets('échoue sur un Text avec un tiret cadratin', (tester) async {
      await tester.pumpWidget(_page(const Text('Planning \u2014 semaine')));
      expect(() => expectCleanFrenchText(tester), throwsA(isA<TestFailure>()));
    });

    testWidgets('échoue sur un Text.rich avec un emoji', (tester) async {
      await tester.pumpWidget(_page(const Text.rich(TextSpan(text: 'Super ', children: [TextSpan(text: '\u{2728}')]))));
      expect(() => expectCleanFrenchText(tester), throwsA(isA<TestFailure>()));
    });
  });

  group('expectA11yGuidelines', () {
    testWidgets('passe sur un bouton nommé et assez grand', (tester) async {
      await tester.pumpWidget(_page(Center(child: ElevatedButton(onPressed: () {}, child: const Text('Valider')))));
      await expectA11yGuidelines(tester);
    });

    testWidgets('échoue sur une zone tactile trop petite et sans nom', (tester) async {
      await tester.pumpWidget(_page(Center(
        child: GestureDetector(onTap: () {}, child: const SizedBox(width: 20, height: 20)),
      )));
      TestFailure? failure;
      try {
        await expectA11yGuidelines(tester);
      } on TestFailure catch (e) {
        failure = e;
      }
      expect(failure, isNotNull);
    });
  });

  group('périmètres', () {
    testWidgets('inSection garde le bouton de la bonne section', (tester) async {
      final taps = <String>[];
      await tester.pumpWidget(_page(Column(children: [
        _section('La ville', onEdit: () => taps.add('ville')),
        _section('Le cercle', onEdit: () => taps.add('cercle')),
      ])));
      expect(find.text('Modifier'), findsNWidgets(2));
      expect(inSection('La ville', find.text('Modifier')), findsOneWidget);
      await tester.tap(inSection('Le cercle', find.text('Modifier')));
      expect(taps, ['cercle']);
    });

    testWidgets('inCardOf garde la carte dont le titre est donné', (tester) async {
      await tester.pumpWidget(_page(ListView(children: [
        Card(child: _section('Atelier chant')),
        Card(child: _section('Atelier jardin')),
      ])));
      expect(inCardOf('Atelier jardin', find.text('Modifier')), findsOneWidget);
      expect(inCardOf('Atelier jardin', find.text('Atelier chant')), findsNothing);
    });

    testWidgets('inDialog ne voit que le dialogue', (tester) async {
      await tester.pumpWidget(_page(Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => AlertDialog(
              content: const Text('Supprimer ?'),
              actions: [TextButton(onPressed: () {}, child: const Text('Annuler'))],
            ),
          ),
          child: const Text('Annuler'),
        ),
      )));
      expect(inDialog(find.text('Annuler')), findsNothing);
      await tester.tap(find.text('Annuler'));
      await tester.pump();
      expect(find.text('Annuler'), findsNWidgets(2));
      expect(inDialog(find.text('Annuler')), findsOneWidget);
    });

    testWidgets('tapNav vise la barre de navigation, pas un segment du même nom', (tester) async {
      var selected = 0;
      await tester.pumpWidget(MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Liste')),
                ButtonSegment(value: 1, label: Text('Planning')),
              ],
              selected: const {0},
              onSelectionChanged: (_) {},
            ),
            bottomNavigationBar: SimoneBarre(
              selectedIndex: selected,
              onDestinationSelected: (i) => setState(() => selected = i),
              destinations: const [
                SimoneDestination(icon: Icons.people_outline, label: 'Cercle'),
                SimoneDestination(icon: Icons.event_note_outlined, label: 'Planning'),
              ],
            ),
          ),
        ),
      ));
      expect(find.text('Planning'), findsNWidgets(2));
      await tapNav(tester, 'Planning');
      expect(selected, 1);
    });
  });

  group('attente bornée', () {
    testWidgets('pumpUntilFound attend un texte malgré un indicateur qui tourne', (tester) async {
      await tester.pumpWidget(_page(const _Delayed(Duration(seconds: 2))));
      await pumpUntilFound(tester, find.text('Chargé'), timeout: const Duration(seconds: 5));
      expect(find.text('Chargé'), findsOneWidget);
    });

    testWidgets('pumpUntilFound échoue au délai avec un message qui nomme la recherche', (tester) async {
      await tester.pumpWidget(_page(const _Delayed(Duration(seconds: 30))));
      TestFailure? failure;
      try {
        await pumpUntilFound(tester, find.text('Chargé'), timeout: const Duration(seconds: 1));
      } on TestFailure catch (e) {
        failure = e;
      }
      expect(failure?.message, allOf(contains('Chargé'), contains('1 s')));
      // Laisse le minuteur de _Delayed se terminer : le test ne doit rien laisser en attente.
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets('pumpUntilGone attend la fin du chargement', (tester) async {
      await tester.pumpWidget(_page(const _Delayed(Duration(seconds: 2))));
      await pumpUntilGone(tester, find.byType(CircularProgressIndicator), timeout: const Duration(seconds: 5));
      expect(find.text('Chargé'), findsOneWidget);
    });

    testWidgets('scrollTo amène à l\'écran un élément du bas de la liste', (tester) async {
      await tester.pumpWidget(_page(ListView(children: [for (var i = 0; i < 60; i++) ListTile(title: Text('Ligne $i'))])));
      expect(find.text('Ligne 59'), findsNothing);
      await scrollTo(tester, find.text('Ligne 59'));
      expect(find.text('Ligne 59'), findsOneWidget);
    });
  });
}
