import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

Widget _app(ProposeActivity propose, {String? careRecipientId = 'proche-1'}) => MaterialApp(
      home: Scaffold(
        body: ActivitiesPage(
          careRecipientId: careRecipientId,
          listActivities: makeListActivities(
            repository: FakeActivityRepository(Result.ok([
              activity('Atelier mémoire', DateTime(2026, 12, 9, 10)),
              activity('Sortie au théâtre', DateTime(2026, 12, 12, 14)),
            ])),
            now: () => _now,
          ),
          listPastActivities:
              makeListPastActivities(repository: FakeActivityRepository(const Result.ok([])), now: () => _now),
          proposeActivity: propose,
          photoBuilder: fakePhoto,
        ),
      ),
    );

/// Le bouton « Proposer à mon proche » de la carte de l'activité [title].
Finder _button(String title) => find.descendant(
      of: find.widgetWithText(ActivityCard, title),
      matching: find.widgetWithText(FilledButton, 'Proposer à mon proche'),
    );

bool _enabled(WidgetTester tester, String title) => tester.widget<FilledButton>(_button(title)).onPressed != null;

void main() {
  testWidgets('le bouton est inactif tant qu\'aucun proche n\'est choisi', (tester) async {
    final repo = FakeRegistrationRepository();
    await tester.pumpWidget(_app(makeProposeActivity(repository: repo), careRecipientId: null));
    await tester.pumpAndSettle();

    expect(_enabled(tester, 'Atelier mémoire'), isFalse);
    await tester.tap(_button('Atelier mémoire'));
    await tester.pumpAndSettle();
    expect(repo.proposeCalls, 0);
  });

  testWidgets('propose l\'activité, bloque le bouton pendant l\'envoi, puis confirme', (tester) async {
    final repo = FakeRegistrationRepository();
    final answer = Completer<void>();
    final propose = makeProposeActivity(repository: repo);
    await tester.pumpWidget(_app(({required activityId, required careRecipientId}) async {
      await answer.future;
      return propose(activityId: activityId, careRecipientId: careRecipientId);
    }));
    await tester.pumpAndSettle();

    await tester.tap(_button('Atelier mémoire'));
    await tester.pump();
    expect(_enabled(tester, 'Atelier mémoire'), isFalse);
    expect(_enabled(tester, 'Sortie au théâtre'), isTrue);

    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Proposition envoyée.'), findsOneWidget);
    expect(_button('Atelier mémoire'), findsNothing);
    expect(find.text('Déjà proposée'), findsOneWidget);
    expect(repo.registrations, {'Atelier mémoire/proche-1'});
  });

  testWidgets('dit en une phrase que l\'activité est déjà proposée', (tester) async {
    final repo = FakeRegistrationRepository(registrations: ['Atelier mémoire/proche-1']);
    await tester.pumpWidget(_app(makeProposeActivity(repository: repo)));
    await tester.pumpAndSettle();

    await tester.tap(_button('Atelier mémoire'));
    await tester.pumpAndSettle();
    expect(find.text('Tu as déjà proposé cette activité à ton proche.'), findsOneWidget);
    expect(find.text('Déjà proposée'), findsOneWidget);
  });

  testWidgets('montre l\'erreur en phrase et laisse réessayer', (tester) async {
    const error = AppError(AppErrorCode.unexpected, "La proposition n'a pas pu partir. Réessaie.");
    await tester.pumpWidget(_app(makeProposeActivity(repository: FakeRegistrationRepository(failure: error))));
    await tester.pumpAndSettle();

    await tester.tap(_button('Atelier mémoire'));
    await tester.pumpAndSettle();
    expect(find.text(error.message), findsOneWidget);
    expect(_enabled(tester, 'Atelier mémoire'), isTrue);
  });

  testWidgets('oublie « Déjà proposée » quand le proche change', (tester) async {
    final propose = makeProposeActivity(repository: FakeRegistrationRepository());
    await tester.pumpWidget(_app(propose));
    await tester.pumpAndSettle();
    await tester.tap(_button('Atelier mémoire'));
    await tester.pumpAndSettle();
    expect(find.text('Déjà proposée'), findsOneWidget);

    await tester.pumpWidget(_app(propose, careRecipientId: 'proche-2'));
    await tester.pumpAndSettle();
    expect(find.text('Déjà proposée'), findsNothing);
    expect(_enabled(tester, 'Atelier mémoire'), isTrue);
  });
}
