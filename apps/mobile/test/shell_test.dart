import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_mobile/shell.dart';

Widget _shell() => MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => Column(
          children: [
            TextButton(onPressed: () => onSelected('proche-1'), child: const Text('Choisir Mamie')),
            TextButton(onPressed: () => onSelected('proche-2'), child: const Text('Choisir Papi')),
          ],
        ),
        tasksPage: (id) => Text('planning de $id'),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        onSignOut: () {},
      ),
    );

const _noCareRecipient = 'Crée ou choisis d\'abord un proche dans l\'onglet Cercle.';

void main() {
  testWidgets('Planning attend qu\'un proche soit choisi', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(find.text(_noCareRecipient), findsOneWidget);
  });

  testWidgets('Journal attend qu\'un proche soit choisi', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text(_noCareRecipient), findsOneWidget);
    expect(find.textContaining('journal de'), findsNothing);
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

  testWidgets('Journal suit le proche choisi dans Cercle', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('journal de proche-1'), findsOneWidget);

    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Papi'));
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('journal de proche-2'), findsOneWidget);
    expect(find.text('journal de proche-1'), findsNothing);
  });
}
