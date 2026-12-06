import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/presentation/activity_card.dart';
import 'package:vca_activities/src/presentation/activity_labels.dart';

import 'fake_activity_repository.dart';
import 'fake_photo.dart';

final _now = DateTime(2026, 12, 5, 10);

Widget _card(ActivityCard card) => MaterialApp(
  home: Scaffold(body: ListView(children: [card])),
);

void main() {
  test('date de carte : jour de la semaine, sans l\'année de l\'an en cours', () {
    expect(cardDateLabel(DateTime(2026, 12, 13, 15), _now), 'Dimanche 13 décembre, 15 h');
    expect(cardDateLabel(DateTime(2026, 12, 9, 10, 5), _now), 'Mercredi 9 décembre, 10 h 05');
    expect(cardDateLabel(DateTime(2027, 1, 4, 14, 30), _now), 'Lundi 4 janvier 2027, 14 h 30');
  });

  testWidgets('une ligne de carte commence par une majuscule', (tester) async {
    await tester.pumpWidget(
      _card(
        ActivityCard(
          activity: Activity(
            id: 'jardin',
            title: 'Atelier jardin',
            theme: 'Nature',
            startsAt: DateTime(2026, 12, 9, 9),
            location: 'Jardin partagé',
            capacity: null,
          ),
          now: _now,
          photoBuilder: fakePhoto,
        ),
      ),
    );
    expect(find.text('Places non communiquées'), findsOneWidget);
  });

  testWidgets('une carte à venir : titre, date, lieu, places et bouton pleine largeur', (
    tester,
  ) async {
    await tester.pumpWidget(
      _card(
        ActivityCard(
          activity: activity(
            'Thé dansant',
            DateTime(2026, 12, 13, 15),
            location: 'Salle des fêtes',
            capacity: 1,
          ),
          now: _now,
          photoBuilder: fakePhoto,
          action: FilledButton(onPressed: () {}, child: const Text('Proposer à mon proche')),
        ),
      ),
    );

    expect(find.byType(Card), findsOneWidget);
    expect(find.text('Thé dansant'), findsOneWidget);
    expect(find.text('Dimanche 13 décembre, 15 h'), findsOneWidget);
    expect(find.text('Salle des fêtes'), findsOneWidget);
    expect(find.text('1 place'), findsOneWidget);
    expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);
    expect(find.byIcon(Icons.place_outlined), findsOneWidget);
    final card = tester.getSize(find.byType(Card));
    final button = tester.getSize(find.byType(FilledButton));
    expect(button.width, greaterThan(card.width * 0.8));
    expect(find.byType(AspectRatio), findsNothing);
    expect(find.text('En cours'), findsNothing);
  });

  testWidgets('montre la première photo en tête de carte, en 16/9', (tester) async {
    await tester.pumpWidget(
      _card(
        ActivityCard(
          activity: activity(
            'Thé dansant',
            DateTime(2026, 12, 13, 15),
            photos: ['https://example.test/1.jpg', 'https://example.test/2.jpg'],
          ),
          now: _now,
          photoBuilder: fakePhoto,
        ),
      ),
    );

    expect(find.byKey(const ValueKey('https://example.test/1.jpg')), findsOneWidget);
    expect(find.byKey(const ValueKey('https://example.test/2.jpg')), findsNothing);
    expect(tester.widget<AspectRatio>(find.byType(AspectRatio)).aspectRatio, 16 / 9);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Photo 1 sur 2 de Thé dansant',
      ),
      findsOneWidget,
    );
  });

  testWidgets('dit « En cours » et le nombre de photos d\'une carte passée', (tester) async {
    await tester.pumpWidget(
      _card(
        ActivityCard(
          activity: activity(
            'Gym douce',
            DateTime(2026, 12, 5, 9),
            endsAt: DateTime(2026, 12, 5, 11),
          ),
          now: _now,
          photoBuilder: fakePhoto,
        ),
      ),
    );
    expect(find.text('En cours'), findsOneWidget);

    await tester.pumpWidget(
      _card(
        ActivityCard(
          activity: activity('Loto', DateTime(2026, 12, 1, 15), photos: ['a', 'b']),
          now: _now,
          photoBuilder: fakePhoto,
          past: true,
        ),
      ),
    );
    expect(find.text('2 photos'), findsOneWidget);
    expect(find.text('12 places'), findsNothing);

    await tester.pumpWidget(
      _card(
        ActivityCard(
          activity: activity('Loto', DateTime(2026, 12, 1, 15)),
          now: _now,
          photoBuilder: fakePhoto,
          past: true,
        ),
      ),
    );
    expect(find.text('Aucune photo'), findsOneWidget);
  });
}
