import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/suggestion_criteria.dart';
import 'package:vca_activities/src/domain/usecases/list_activities.dart';
import 'package:vca_activities/src/domain/usecases/list_past_activities.dart';
import 'package:vca_activities/src/domain/usecases/propose_activity.dart';
import 'package:vca_activities/src/domain/usecases/load_suggestion_criteria.dart';
import 'package:vca_activities/src/presentation/activities_page.dart';
import 'package:vca_activities/src/presentation/activity_card.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_activity_repository.dart';
import 'fake_photo.dart';
import 'fake_registration_repository.dart';

final _now = DateTime(2026, 12, 5, 10);

const _invite = 'Renseigne la ville ou les centres d\'intérêt de ton proche dans l\'onglet '
    'Cercle pour voir ici des activités qui lui correspondent.';

final _upcoming = [
  activity('Loto', DateTime(2026, 12, 7, 14), theme: 'Jeux', location: 'Salle des fêtes'),
  activity('Chorale', DateTime(2026, 12, 8, 14), theme: 'Musique', location: 'Église'),
  activity('Balade', DateTime(2026, 12, 9, 14), theme: 'Nature', location: 'Parc', organizationAddress: '1 place, Lyon'),
];

Widget _app(LoadSuggestionCriteria load, {String? careRecipientId = 'proche-1'}) => MaterialApp(
      home: Scaffold(
        body: ActivitiesPage(
          careRecipientId: careRecipientId,
          listActivities: makeListActivities(repository: FakeActivityRepository(Result.ok(_upcoming)), now: () => _now),
          listPastActivities:
              makeListPastActivities(repository: FakeActivityRepository(const Result.ok([])), now: () => _now),
          proposeActivity: makeProposeActivity(repository: FakeRegistrationRepository()),
          loadSuggestionCriteria: load,
          photoBuilder: fakePhoto,
          now: () => _now,
        ),
      ),
    );

LoadSuggestionCriteria _criteria(List<String> interests, String? city) =>
    (_) async => Result.ok(SuggestionCriteria(interests: interests, city: city));

List<String?> _titles(WidgetTester tester) => tester
    .widgetList<ActivityCard>(find.byType(ActivityCard))
    .map((card) => card.activity.title)
    .toList();

/// Un écran assez haut pour que la liste construise toutes ses lignes.
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400) * tester.view.devicePixelRatio;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('montre les suggestions au-dessus de toutes les activités', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(_criteria(['Musique'], 'Lyon')));
    await tester.pumpAndSettle();

    expect(find.text('Suggestions pour ton proche'), findsOneWidget);
    expect(find.text('Toutes les activités'), findsOneWidget);
    expect(_titles(tester), ['Chorale', 'Balade', 'Loto', 'Chorale', 'Balade']);
    expect(find.text(_invite), findsNothing);
  });

  testWidgets('n\'a pas de section quand aucune activité ne correspond', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(_criteria(['Peinture'], null)));
    await tester.pumpAndSettle();

    expect(find.text('Suggestions pour ton proche'), findsNothing);
    expect(find.text(_invite), findsNothing);
    expect(_titles(tester), ['Loto', 'Chorale', 'Balade']);
  });

  testWidgets('sans intérêt ni ville, invite à les renseigner, puis actualise', (tester) async {
    _tall(tester);
    var answer = const SuggestionCriteria(interests: [], city: null);
    final ids = <String>[];
    await tester.pumpWidget(_app((id) async {
      ids.add(id);
      return Result.ok(answer);
    }));
    await tester.pumpAndSettle();

    expect(find.text(_invite), findsOneWidget);
    expect(find.text('Suggestions pour ton proche'), findsNothing);
    expect(_titles(tester), ['Loto', 'Chorale', 'Balade']);

    answer = const SuggestionCriteria(interests: [], city: 'lyon');
    await tester.tap(find.text('Actualiser'));
    await tester.pumpAndSettle();

    expect(ids, ['proche-1', 'proche-1']);
    expect(find.text(_invite), findsNothing);
    expect(_titles(tester), ['Balade', 'Loto', 'Chorale', 'Balade']);
  });

  testWidgets('garde la liste quand les suggestions ne se chargent pas, et réessaie', (tester) async {
    _tall(tester);
    var calls = 0;
    await tester.pumpWidget(_app((_) async {
      calls++;
      return calls == 1
          ? const Result.err(AppError(AppErrorCode.unexpected, "Les suggestions n'ont pas pu se charger. Réessaie."))
          : const Result.ok(SuggestionCriteria(interests: ['Jeux'], city: null));
    }));
    await tester.pumpAndSettle();

    expect(find.text("Les suggestions n'ont pas pu se charger. Réessaie."), findsOneWidget);
    expect(_titles(tester), ['Loto', 'Chorale', 'Balade']);

    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(_titles(tester), ['Loto', 'Loto', 'Chorale', 'Balade']);
  });

  testWidgets('cache les suggestions pendant une recherche et sur les activités passées', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(_criteria(['Musique'], null)));
    await tester.pumpAndSettle();
    expect(find.text('Suggestions pour ton proche'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'loto');
    await tester.pump();
    expect(find.text('Suggestions pour ton proche'), findsNothing);
    expect(_titles(tester), ['Loto']);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Passées'));
    await tester.pumpAndSettle();
    expect(find.text('Suggestions pour ton proche'), findsNothing);
  });

  testWidgets('sans proche choisi, ni section ni invitation', (tester) async {
    _tall(tester);
    var calls = 0;
    await tester.pumpWidget(_app((_) async {
      calls++;
      return const Result.ok(SuggestionCriteria(interests: [], city: null));
    }, careRecipientId: null));
    await tester.pumpAndSettle();

    expect(calls, 0);
    expect(find.text(_invite), findsNothing);
    expect(_titles(tester), ['Loto', 'Chorale', 'Balade']);
  });

  testWidgets('recharge au changement de proche et ignore la réponse de l\'ancien', (tester) async {
    _tall(tester);
    final answers = <String, Completer<Result<SuggestionCriteria>>>{
      'proche-1': Completer(),
      'proche-2': Completer(),
    };
    Future<Result<SuggestionCriteria>> load(String id) => answers[id]!.future;

    await tester.pumpWidget(_app(load));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app(load, careRecipientId: 'proche-2'));
    answers['proche-2']!.complete(const Result.ok(SuggestionCriteria(interests: ['Jeux'], city: null)));
    await tester.pumpAndSettle();
    answers['proche-1']!.complete(const Result.ok(SuggestionCriteria(interests: ['Musique'], city: null)));
    await tester.pumpAndSettle();

    expect(_titles(tester), ['Loto', 'Loto', 'Chorale', 'Balade']);
  });
}
