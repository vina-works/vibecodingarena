import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/domain/usecases/list_activities.dart';
import 'package:vca_activities/src/presentation/activities_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_activity_repository.dart';

final _now = DateTime(2026, 12, 5, 10);

Widget _app(ListActivities listActivities) => MaterialApp(
      home: Scaffold(body: ActivitiesPage(careRecipientId: 'proche-1', listActivities: listActivities)),
    );

ListActivities _listing(Result<List<Activity>> result) =>
    makeListActivities(repository: FakeActivityRepository(result), now: () => _now);

List<String?> _titles(WidgetTester tester) => tester
    .widgetList<ListTile>(find.byType(ListTile))
    .map((tile) => (tile.title! as Text).data)
    .toList();

final _activities = [
  activity('Sortie au théâtre', DateTime(2026, 12, 12, 14, 30), theme: 'Culture', location: 'Théâtre municipal', capacity: 20),
  activity('Loto passé', DateTime(2026, 12, 1, 15), theme: 'Jeux'),
  activity('Atelier mémoire', DateTime(2026, 12, 9, 10, 5), theme: 'Santé', location: 'Maison des associations', capacity: 1),
];

void main() {
  testWidgets('affiche les activités à venir avec titre, date, lieu et places', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok(_activities))));
    await tester.pumpAndSettle();

    expect(_titles(tester), ['Atelier mémoire', 'Sortie au théâtre']);
    expect(find.text('le 9 décembre 2026 à 10 h 05, Maison des associations, 1 place'), findsOneWidget);
    expect(find.text('le 12 décembre 2026 à 14 h 30, Théâtre municipal, 20 places'), findsOneWidget);
    expect(find.text('Loto passé'), findsNothing);
  });

  testWidgets('ne garde que les activités dont le titre ou le thème contient le mot', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok(_activities))));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'theatre');
    await tester.pump();
    expect(_titles(tester), ['Sortie au théâtre']);

    await tester.enterText(find.byType(TextField), 'SANTÉ');
    await tester.pump();
    expect(_titles(tester), ['Atelier mémoire']);

    await tester.enterText(find.byType(TextField), 'piscine');
    await tester.pump();
    expect(find.byType(ListTile), findsNothing);
    expect(find.text('Aucune activité ne correspond à ta recherche. Essaie un autre mot.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(_titles(tester), ['Atelier mémoire', 'Sortie au théâtre']);
  });

  testWidgets('le dit en une phrase quand aucune activité n\'est à venir', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok([activity('Loto passé', DateTime(2026, 12, 1))]))));
    await tester.pumpAndSettle();

    expect(find.text("Aucune activité n'est prévue pour le moment. Reviens bientôt, les structures en publient régulièrement."), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('montre le chargement, puis l\'erreur en phrase, et réessaie', (tester) async {
    var calls = 0;
    var answer = Completer<Result<List<Activity>>>();
    Future<Result<List<Activity>>> listActivities() {
      calls++;
      return answer.future;
    }

    await tester.pumpWidget(_app(listActivities));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.err(AppError(AppErrorCode.unexpected, "Les activités n'ont pas pu se charger. Réessaie.")));
    await tester.pumpAndSettle();
    expect(find.text("Les activités n'ont pas pu se charger. Réessaie."), findsOneWidget);

    answer = Completer();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(Result.ok([activity('Atelier mémoire', DateTime(2026, 12, 9))]));
    await tester.pumpAndSettle();
    expect(_titles(tester), ['Atelier mémoire']);
  });
}
