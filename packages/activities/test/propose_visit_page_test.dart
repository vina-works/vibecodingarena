import 'dart:async';
import 'dart:ui' as ui;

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
  DateTime? pageNow,
}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
    child: child!,
  ),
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
      now: () => pageNow ?? _now,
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

  /// Règle l'heure du sélecteur ouvert, en passant par la saisie au clavier.
  Future<void> setTime(WidgetTester tester, String hour, String minute) async {
    await tester.tap(find.byTooltip('Switch to text input mode'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), hour);
    await tester.enterText(fields.at(1), minute);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets('choisit le jour, puis le début et la fin avec les sélecteurs', (tester) async {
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

    await tester.tap(find.text('à 16h00'));
    await tester.pumpAndSettle();
    await setTime(tester, '18', '30');
    expect(find.text('à 18h30'), findsOneWidget);

    await tester.tap(find.text('Envoyer la proposition'));
    await tester.pumpAndSettle();

    expect(repo.proposed.single.startsAt, DateTime(2026, 12, 20, 15));
    expect(repo.proposed.single.endsAt, DateTime(2026, 12, 20, 18, 30));
  });

  testWidgets('changer le début garde la durée : la fin suit', (tester) async {
    final repo = FakeVisitRepository();
    await tester.pumpWidget(_app(makeProposeVisit(repository: repo, now: () => _now)));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('De 15h00'));
    await tester.pumpAndSettle();
    await setTime(tester, '17', '00');
    expect(find.text('De 17h00'), findsOneWidget);
    expect(find.text('à 18h00'), findsOneWidget);

    await tester.tap(find.text('Envoyer la proposition'));
    await tester.pumpAndSettle();
    expect(repo.proposed.single.startsAt, DateTime(2026, 12, 6, 17));
    expect(repo.proposed.single.endsAt, DateTime(2026, 12, 6, 18));
  });

  testWidgets('demain est le jour suivant, même le 31 décembre', (tester) async {
    final repo = FakeVisitRepository();
    final lateNow = DateTime(2026, 12, 31, 23, 30);
    await tester.pumpWidget(_app(makeProposeVisit(repository: repo, now: () => lateNow), pageNow: lateNow));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    expect(find.text('Le 01/01/2027'), findsOneWidget);
  });

  testWidgets('pendant l\'envoi, la boîte ne se ferme ni sur un tap à côté ni sur le retour', (tester) async {
    final repo = FakeVisitRepository();
    final answer = Completer<void>();
    final propose = makeProposeVisit(repository: repo, now: () => _now);
    await tester.pumpWidget(_app(({
      required String careRecipientId,
      required DateTime startsAt,
      required DateTime endsAt,
      String message = '',
      String? location,
    }) async {
      await answer.future;
      return propose(careRecipientId: careRecipientId, startsAt: startsAt, endsAt: endsAt);
    }));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Envoyer la proposition'));
    await tester.pump();
    expect(find.text('Envoi...'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Envoi...')).onPressed, isNull);

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Proposer une visite à ton proche'), findsOneWidget);

    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Proposer une visite à ton proche'), findsNothing);
    expect(find.text('Proposition de visite envoyée.'), findsOneWidget);
    expect(repo.proposed, hasLength(1));
  });

  testWidgets('un tap à côté de la boîte ne la ferme pas, hors envoi non plus', (tester) async {
    await tester.pumpWidget(_app(makeProposeVisit(repository: FakeVisitRepository(), now: () => _now)));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(find.text('Proposer une visite à ton proche'), findsOneWidget);
  });

  testWidgets('montre l\'erreur du repository dans la boîte, qui reste ouverte', (tester) async {
    const failure = AppError(AppErrorCode.forbidden, "L'accès de ce cercle est suspendu.");
    final repo = FakeVisitRepository(failure: failure);
    await tester.pumpWidget(_app(makeProposeVisit(repository: repo, now: () => _now)));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Envoyer la proposition'));
    await tester.pumpAndSettle();

    expect(find.text(failure.message), findsOneWidget);
    expect(find.text('Proposer une visite à ton proche'), findsOneWidget);
    expect(find.text('Envoyer la proposition'), findsOneWidget);
  });

  testWidgets('les champs bornent la saisie comme la base, et les boutons se lisent à voix haute', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(makeProposeVisit(repository: FakeVisitRepository(), now: () => _now)));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Message (facultatif)')).maxLength, 500);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Lieu (facultatif)')).maxLength, 200);
    expect(find.bySemanticsLabel('Jour de la visite, le 06/12/2026. Appuie pour changer'), findsOneWidget);
    expect(find.bySemanticsLabel('Début de la visite, à 15h00. Appuie pour changer'), findsOneWidget);
    expect(find.bySemanticsLabel('Fin de la visite, à 16h00. Appuie pour changer'), findsOneWidget);
    // Le libellé ne doit pas coûter l'action : sans « appuyer », un lecteur d'écran
    // lit le bouton mais ne peut pas l'ouvrir.
    for (final label in [
      'Jour de la visite, le 06/12/2026. Appuie pour changer',
      'Début de la visite, à 15h00. Appuie pour changer',
      'Fin de la visite, à 16h00. Appuie pour changer',
    ]) {
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      expect(node.getSemanticsData().hasAction(ui.SemanticsAction.tap), isTrue, reason: label);
    }
    handle.dispose();
  });

  testWidgets('avec un texte deux fois plus grand, la boîte ne déborde pas', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_app(makeProposeVisit(repository: FakeVisitRepository(), now: () => _now)));
    await tester.pumpAndSettle();
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    expect(find.text('Proposer une visite à ton proche'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
