import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/usecases/list_activities.dart';
import 'package:vca_activities/src/domain/usecases/list_past_activities.dart';
import 'package:vca_activities/src/domain/usecases/propose_activity.dart';
import 'package:vca_activities/src/domain/usecases/propose_visit.dart';
import 'package:vca_activities/src/presentation/activities_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_activity_repository.dart';
import 'fake_photo.dart';
import 'fake_registration_repository.dart';
import 'fake_visit_repository.dart';

final _now = DateTime(2026, 12, 5, 10);

Widget _app(
  ProposeVisit? proposeVisit, {
  String? careRecipientId = 'proche-1',
}) => MaterialApp(
  home: Scaffold(
    body: ActivitiesPage(
      careRecipientId: careRecipientId,
      listActivities: makeListActivities(
        repository: FakeActivityRepository(const Result.ok([])),
        now: () => _now,
      ),
      listPastActivities: makeListPastActivities(
        repository: FakeActivityRepository(const Result.ok([])),
        now: () => _now,
      ),
      proposeActivity: makeProposeActivity(
        repository: FakeRegistrationRepository(),
      ),
      proposeVisit: proposeVisit,
      photoBuilder: fakePhoto,
      now: () => _now,
    ),
  ),
);

final _openButton = find.widgetWithText(FilledButton, 'Proposer une visite');

void main() {
  testWidgets('sans use case, l\'écran ne propose pas de visite', (
    tester,
  ) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();

    expect(find.text('Proposer une visite'), findsNothing);
  });

  testWidgets('le bouton est inactif tant qu\'aucun proche n\'est choisi', (
    tester,
  ) async {
    final repo = FakeVisitRepository();
    await tester.pumpWidget(
      _app(
        makeProposeVisit(repository: repo, now: () => _now),
        careRecipientId: null,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<FilledButton>(_openButton).onPressed, isNull);
  });

  testWidgets(
    'propose la visite de demain 15 h à 16 h avec message et lieu, puis confirme',
    (tester) async {
      final repo = FakeVisitRepository();
      await tester.pumpWidget(
        _app(makeProposeVisit(repository: repo, now: () => _now)),
      );
      await tester.pumpAndSettle();

      await tester.tap(_openButton);
      await tester.pumpAndSettle();
      expect(find.text('Proposer une visite à ton proche'), findsOneWidget);
      expect(find.textContaining('jamais imposée'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Message (facultatif)'),
        'Je viens avec des gâteaux.',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Lieu (facultatif)'),
        'Chez toi',
      );
      await tester.tap(find.text('Envoyer la proposition'));
      await tester.pumpAndSettle();

      expect(repo.proposed, hasLength(1));
      final sent = repo.proposed.single;
      expect(sent.careRecipientId, 'proche-1');
      expect(sent.startsAt, DateTime(2026, 12, 6, 15));
      expect(sent.endsAt, DateTime(2026, 12, 6, 16));
      expect(sent.message, 'Je viens avec des gâteaux.');
      expect(sent.location, 'Chez toi');
      expect(find.text('Proposer une visite à ton proche'), findsNothing);
      expect(find.text('Proposition de visite envoyée.'), findsOneWidget);
    },
  );

  testWidgets(
    'montre l\'erreur en phrase, garde la boîte ouverte et laisse réessayer',
    (tester) async {
      final repo = FakeVisitRepository();
      await tester.pumpWidget(
        _app(makeProposeVisit(repository: repo, now: () => _now)),
      );
      await tester.pumpAndSettle();

      await tester.tap(_openButton);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Lieu (facultatif)'),
        'a',
      );
      await tester.tap(find.text('Envoyer la proposition'));
      await tester.pumpAndSettle();

      expect(find.text('Le lieu fait de 2 à 200 caractères.'), findsOneWidget);
      expect(find.text('Proposer une visite à ton proche'), findsOneWidget);
      expect(repo.proposed, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextField, 'Lieu (facultatif)'),
        'Chez toi',
      );
      await tester.tap(find.text('Envoyer la proposition'));
      await tester.pumpAndSettle();
      expect(repo.proposed, hasLength(1));
      expect(find.text('Le lieu fait de 2 à 200 caractères.'), findsNothing);
    },
  );

  testWidgets('choisit le jour et les heures avec les sélecteurs', (tester) async {
    final repo = FakeVisitRepository();
    await tester.pumpWidget(_app(makeProposeVisit(repository: repo, now: () => _now)));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Le 06/12/2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Le 20/12/2026'), findsOneWidget);

    for (final label in ['De 15h00', 'à 16h00']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Envoyer la proposition'));
    await tester.pumpAndSettle();

    expect(repo.proposed.single.startsAt, DateTime(2026, 12, 20, 15));
    expect(repo.proposed.single.endsAt, DateTime(2026, 12, 20, 16));
  });

  testWidgets('Annuler ferme la boîte sans rien envoyer', (tester) async {
    final repo = FakeVisitRepository();
    await tester.pumpWidget(
      _app(makeProposeVisit(repository: repo, now: () => _now)),
    );
    await tester.pumpAndSettle();

    await tester.tap(_openButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(find.text('Proposer une visite à ton proche'), findsNothing);
    expect(repo.proposed, isEmpty);
  });
}
