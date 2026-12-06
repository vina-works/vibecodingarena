import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/domain/usecases/list_activities.dart';
import 'package:vca_activities/src/domain/usecases/list_past_activities.dart';
import 'package:vca_activities/src/domain/usecases/propose_activity.dart';
import 'package:vca_activities/src/presentation/activities_page.dart';
import 'package:vca_activities/src/presentation/activity_card.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_activity_repository.dart';
import 'fake_photo.dart';
import 'fake_registration_repository.dart';

final _now = DateTime(2026, 12, 5, 10);
DateTime _nowFixe() => _now;

Widget _app(
  ListActivities listActivities, {
  ListPastActivities? listPastActivities,
  DateTime Function() now = _nowFixe,
}) =>
    MaterialApp(
      home: Scaffold(
        body: ActivitiesPage(
          careRecipientId: 'proche-1',
          listActivities: listActivities,
          listPastActivities: listPastActivities ?? _pastListing(const Result.ok([])),
          proposeActivity: makeProposeActivity(repository: FakeRegistrationRepository()),
          photoBuilder: fakePhoto,
          now: now,
        ),
      ),
    );

ListPastActivities _pastListing(Result<List<Activity>> result) =>
    makeListPastActivities(repository: FakeActivityRepository(result), now: () => _now);

ListActivities _listing(Result<List<Activity>> result) =>
    makeListActivities(repository: FakeActivityRepository(result), now: () => _now);

List<String?> _titles(WidgetTester tester) => tester
    .widgetList<ActivityCard>(find.byType(ActivityCard))
    .map((card) => card.activity.title)
    .toList();

final _activities = [
  activity('Sortie au théâtre', DateTime(2026, 12, 12, 14, 30), theme: 'Culture', location: 'Théâtre municipal', capacity: 20),
  activity('Loto passé', DateTime(2026, 12, 1, 15), theme: 'Jeux'),
  activity('Atelier mémoire', DateTime(2026, 12, 9, 10, 5), theme: 'Santé', location: 'Maison des associations', capacity: 1),
];

void main() {
  testWidgets('affiche les activités à venir en cartes avec titre, date, lieu et places', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok(_activities))));
    await tester.pumpAndSettle();

    expect(_titles(tester), ['Atelier mémoire', 'Sortie au théâtre']);
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.byType(ListTile), findsNothing);
    expect(find.text('Mercredi 9 décembre, 10 h 05'), findsOneWidget);
    expect(find.text('Maison des associations'), findsOneWidget);
    expect(find.text('1 place'), findsOneWidget);
    expect(find.text('Samedi 12 décembre, 14 h 30'), findsOneWidget);
    expect(find.text('Théâtre municipal'), findsOneWidget);
    expect(find.text('20 places'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Proposer à mon proche'), findsNWidgets(2));
    expect(find.text('Loto passé'), findsNothing);
  });

  testWidgets('dit « En cours » sur la ligne d\'une activité commencée', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok([
      activity('Gym douce', DateTime(2026, 12, 5, 9), endsAt: DateTime(2026, 12, 5, 11)),
      activity('Sortie au théâtre', DateTime(2026, 12, 12, 14, 30), endsAt: DateTime(2026, 12, 12, 17)),
    ]))));
    await tester.pumpAndSettle();

    expect(_titles(tester), ['Gym douce', 'Sortie au théâtre']);
    expect(find.text('En cours'), findsOneWidget);
    expect(
      find.descendant(of: find.widgetWithText(ActivityCard, 'Gym douce'), matching: find.text('En cours')),
      findsOneWidget,
    );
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
    expect(find.byType(ActivityCard), findsNothing);
    expect(find.text('Aucune activité ne correspond à ta recherche. Essaie un autre mot.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(_titles(tester), ['Atelier mémoire', 'Sortie au théâtre']);
  });

  testWidgets('le dit en une phrase quand aucune activité n\'est à venir', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok([activity('Loto passé', DateTime(2026, 12, 1))]))));
    await tester.pumpAndSettle();

    expect(find.text("Aucune activité n'est prévue pour le moment. Reviens bientôt, les structures en publient régulièrement."), findsOneWidget);
    expect(find.byType(ActivityCard), findsNothing);
  });

  testWidgets('bascule sur les activités passées, la plus récente en premier, avec leurs photos', (tester) async {
    var pastCalls = 0;
    final listPast = _pastListing(Result.ok([
      ..._activities,
      activity('Atelier cuisine', DateTime(2026, 11, 20, 14), location: 'Cuisine du foyer', photos: ['a', 'b']),
    ]));
    await tester.pumpWidget(_app(
      _listing(Result.ok(_activities)),
      listPastActivities: () {
        pastCalls++;
        return listPast();
      },
    ));
    await tester.pumpAndSettle();
    expect(pastCalls, 0);

    await tester.tap(find.text('Passées'));
    await tester.pumpAndSettle();
    expect(_titles(tester), ['Loto passé', 'Atelier cuisine']);
    expect(find.text('Vendredi 20 novembre, 14 h'), findsOneWidget);
    expect(find.text('Cuisine du foyer'), findsOneWidget);
    expect(find.text('2 photos'), findsOneWidget);
    expect(find.text('Mardi 1 décembre, 15 h'), findsOneWidget);
    expect(find.text('Aucune photo'), findsOneWidget);
    expect(find.byKey(const ValueKey('a')), findsOneWidget);

    await tester.tap(find.text('À venir'));
    await tester.pumpAndSettle();
    expect(_titles(tester), ['Atelier mémoire', 'Sortie au théâtre']);

    await tester.tap(find.text('Passées'));
    await tester.pumpAndSettle();
    expect(pastCalls, 1);
  });

  testWidgets('ouvre la galerie d\'une activité passée d\'un tap', (tester) async {
    await tester.pumpWidget(_app(
      _listing(Result.ok(_activities)),
      listPastActivities: _pastListing(Result.ok([
        activity('Atelier cuisine', DateTime(2026, 11, 20), photos: ['https://example.test/1.jpg']),
      ])),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Passées'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Atelier cuisine'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('https://example.test/1.jpg')), findsOneWidget);
  });

  testWidgets('le dit en une phrase quand aucune activité n\'est passée', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok(_activities))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Passées'));
    await tester.pumpAndSettle();

    expect(find.text("Aucune activité n'est encore passée. Les photos arrivent après chaque activité."), findsOneWidget);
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

  testWidgets('tirer la liste vers le bas recharge les activités à venir', (tester) async {
    var now = DateTime(2026, 12, 5, 10);
    final repository = FakeActivityRepository(Result.ok([
      activity('Gym douce', DateTime(2026, 12, 5, 9), endsAt: DateTime(2026, 12, 5, 11)),
    ]));
    final listActivities = makeListActivities(repository: repository, now: () => now);

    await tester.pumpWidget(_app(listActivities, now: () => now));
    await tester.pumpAndSettle();

    expect(_titles(tester), ['Gym douce']);
    expect(find.text('En cours'), findsOneWidget);
    expect(repository.calls, 1);

    now = DateTime(2026, 12, 5, 12);
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(repository.calls, 2);
    expect(_titles(tester), isEmpty);
    expect(
      find.text("Aucune activité n'est prévue pour le moment. Reviens bientôt, les structures en publient régulièrement."),
      findsOneWidget,
    );
  });

  testWidgets("l'écran vide se rafraîchit aussi", (tester) async {
    final repository = _TwoCallsActivityRepository(
      first: const Result.ok([]),
      second: Result.ok([activity('Gym douce', DateTime(2026, 12, 9))]),
    );
    final listActivities = makeListActivities(repository: repository, now: () => _now);

    await tester.pumpWidget(_app(listActivities));
    await tester.pumpAndSettle();

    expect(find.text("Aucune activité n'est prévue pour le moment. Reviens bientôt, les structures en publient régulièrement."), findsOneWidget);

    await tester.fling(find.byType(CustomScrollView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(repository.calls, 2);
    expect(_titles(tester), ['Gym douce']);
  });
  testWidgets('construit les lignes à la demande avec un délégué paresseux', (tester) async {
    final items = List.generate(
      50,
      (i) => activity('Activité $i', DateTime(2026, 12, 10 + i, 10)),
    );
    await tester.pumpWidget(_app(_listing(Result.ok(items))));
    await tester.pumpAndSettle();

    final listView = tester.widget<ListView>(find.byType(ListView));
    expect(listView.childrenDelegate, isA<SliverChildBuilderDelegate>());

    expect(find.text('Activité 0'), findsOneWidget);
    expect(find.text('Activité 49'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Activité 49'),
      500,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Activité 49'), findsOneWidget);
  });

}

class _TwoCallsActivityRepository extends FakeActivityRepository {
  _TwoCallsActivityRepository({required this.first, required this.second}) : super(first);
  final Result<List<Activity>> first;
  final Result<List<Activity>> second;

  @override
  Future<Result<List<Activity>>> listUpcomingActivities({required DateTime from}) async {
    calls++;
    lastFrom = from;
    return calls == 1 ? first : second;
  }
}
