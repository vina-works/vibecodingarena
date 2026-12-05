import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/presentation/activity_photos_page.dart';

import 'fake_activity_repository.dart';
import 'fake_photo.dart';

Widget _app(List<String> photos) => MaterialApp(
      home: ActivityPhotosPage(
        activity: activity('Loto du club', DateTime(2026, 11, 20), photos: photos),
        photoBuilder: fakePhoto,
      ),
    );

void main() {
  testWidgets('affiche les photos publiées en galerie, avec un texte alternatif', (tester) async {
    await tester.pumpWidget(_app(['https://example.test/1.jpg', 'https://example.test/2.jpg']));

    expect(find.byType(GridView), findsOneWidget);
    expect(find.byKey(const ValueKey('https://example.test/1.jpg')), findsOneWidget);
    expect(find.byKey(const ValueKey('https://example.test/2.jpg')), findsOneWidget);
    expect(find.bySemanticsLabel('Photo 2 sur 2 de Loto du club'), findsOneWidget);
  });

  testWidgets('le dit en une phrase quand aucune photo n\'est publiée', (tester) async {
    await tester.pumpWidget(_app([]));

    expect(find.text("Aucune photo n'a été publiée pour cette activité."), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
  });

  testWidgets('ouvre une photo en grand d\'un tap', (tester) async {
    await tester.pumpWidget(_app(['https://example.test/1.jpg', 'https://example.test/2.jpg']));

    await tester.tap(find.byKey(const ValueKey('https://example.test/2.jpg')));
    await tester.pumpAndSettle();

    expect(find.byType(PhotoViewerPage), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
    expect(find.descendant(of: find.byType(InteractiveViewer), matching: find.byKey(const ValueKey('https://example.test/2.jpg'))),
        findsOneWidget);
    expect(find.text('Photo 2 sur 2 de Loto du club'), findsOneWidget);
  });

  testWidgets('une photo qui ne se charge pas affiche une icône avec une phrase', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: networkPhoto('pas-une-adresse', semanticLabel: 'Photo 1 sur 1 de Loto du club', fit: BoxFit.cover),
    ));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel("La photo n'a pas pu s'afficher."), findsOneWidget);
  });
}
