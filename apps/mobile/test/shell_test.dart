import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_mobile/shell.dart';

Widget _shell() => MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => TextButton(
          onPressed: () => onSelected('proche-1'),
          child: const Text('Choisir Mamie'),
        ),
        tasksPage: (id) => Text('planning de $id'),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        dictationPage: (id) => Scaffold(body: Text('dictée pour $id')),
        onSignOut: () {},
      ),
    );

void main() {
  testWidgets('Planning attend qu\'un proche soit choisi', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);
  });

  testWidgets('le proche choisi dans Cercle est passé à Planning et Activités', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(find.text('planning de proche-1'), findsOneWidget);
    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    expect(find.text('activités de proche-1'), findsOneWidget);
  });

  testWidgets('Journal attend un proche, puis reçoit celui choisi dans Cercle', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);
    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('journal de proche-1'), findsOneWidget);
  });

  testWidgets('Dicter ne paraît que sur Planning, une fois un proche choisi', (tester) async {
    await tester.pumpWidget(_shell());
    final dictate = find.byTooltip('Dicter');
    expect(dictate, findsNothing);
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(dictate, findsNothing);
    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pump();
    expect(dictate, findsNothing);
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(dictate, findsNothing);
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(dictate, findsOneWidget);
  });

  testWidgets("Dicter ouvre l'écran de dictée pour le proche choisi", (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Dicter'));
    await tester.pumpAndSettle();
    expect(find.text('dictée pour proche-1'), findsOneWidget);
  });
}
