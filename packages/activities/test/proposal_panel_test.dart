import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/presentation/date_format.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_shared/vca_shared.dart';

final _testProposal = ActivityProposal(
  registrationId: 'reg-1',
  activityTitle: 'Atelier poterie',
  startsAt: DateTime(2026, 12, 10, 14, 0),
  endsAt: DateTime(2026, 12, 10, 16, 0),
  location: 'Maison de quartier',
  status: RegistrationStatus.proposee,
);

Widget _testHarness({
  required LoadProposal loadProposal,
  required AnswerProposal answerProposal,
  double width = 400,
  double height = 700,
  ValueChanged<ActivityProposal>? onAnswered,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: width,
        height: height,
        child: ProposalPanel(
          careRecipientId: 'cr-1',
          loadProposal: loadProposal,
          answerProposal: answerProposal,
          onAnswered: onAnswered,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('chargement : indicateur et aucun bouton', (tester) async {
    final completer = Completer<Result<ActivityProposal?>>();
    await tester.pumpWidget(
      _testHarness(
        loadProposal: ({required careRecipientId}) => completer.future,
        answerProposal: ({required registrationId, required accepted}) async =>
            Result.ok(_testProposal),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets(
    'proposition : titre, créneau, textes, aucun TextField ni ListView',
    (tester) async {
      await tester.pumpWidget(
        _testHarness(
          loadProposal: ({required careRecipientId}) async =>
              Result.ok(_testProposal),
          answerProposal:
              ({required registrationId, required accepted}) async =>
                  Result.ok(_testProposal),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('On vous propose'), findsOneWidget);
      expect(find.text('Atelier poterie'), findsOneWidget);
      expect(
        find.text(
          formatActivitySlot(_testProposal.startsAt, _testProposal.endsAt),
        ),
        findsOneWidget,
      );
      expect(find.text('À Maison de quartier'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Oui'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Non'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ListView), findsNothing);
      expect(find.byType(Scrollable), findsNothing);
    },
  );

  testWidgets('une réponse enregistrée est annoncée une seule fois', (
    tester,
  ) async {
    final answered = <ActivityProposal>[];
    await tester.pumpWidget(
      _testHarness(
        loadProposal: ({required careRecipientId}) async =>
            Result.ok(_testProposal),
        answerProposal: ({required registrationId, required accepted}) async =>
            Result.ok(
              ActivityProposal(
                registrationId: registrationId,
                activityTitle: 'Atelier poterie',
                startsAt: _testProposal.startsAt,
                endsAt: _testProposal.endsAt,
                location: 'Maison de quartier',
                status: RegistrationStatus.acceptee,
              ),
            ),
        onAnswered: answered.add,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
    await tester.pumpAndSettle();

    expect(answered, hasLength(1));
    expect(answered.single.status, RegistrationStatus.acceptee);
  });

  testWidgets('une réponse qui échoue reste sans annonce', (tester) async {
    final answered = <ActivityProposal>[];
    await tester.pumpWidget(
      _testHarness(
        loadProposal: ({required careRecipientId}) async =>
            Result.ok(_testProposal),
        answerProposal: ({required registrationId, required accepted}) async =>
            const Result.err(
              AppError(
                AppErrorCode.unexpected,
                "Votre réponse n'a pas pu être enregistrée. Réessayez.",
              ),
            ),
        onAnswered: answered.add,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
    await tester.pumpAndSettle();

    expect(answered, isEmpty);
  });

  testWidgets(
    'petit téléphone (320x568) et texte à 130 % : aucun débordement, gros boutons',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 568,
              child: ProposalPanel(
                careRecipientId: 'cr-1',
                loadProposal: ({required careRecipientId}) async =>
                    Result.ok(_testProposal),
                answerProposal:
                    ({required registrationId, required accepted}) async =>
                        Result.ok(_testProposal),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollable), findsNothing);
      final ouiSize = tester.getSize(find.widgetWithText(FilledButton, 'Oui'));
      final nonSize = tester.getSize(
        find.widgetWithText(OutlinedButton, 'Non'),
      );
      expect(ouiSize.height, greaterThanOrEqualTo(96));
      expect(nonSize.height, greaterThanOrEqualTo(96));
      expect(ouiSize.width, 320);
      expect(nonSize.width, 320);
    },
  );

  testWidgets(
    'les deux boutons font au moins 96 px de haut et toute la largeur disponible',
    (tester) async {
      await tester.pumpWidget(
        _testHarness(
          loadProposal: ({required careRecipientId}) async =>
              Result.ok(_testProposal),
          answerProposal:
              ({required registrationId, required accepted}) async =>
                  Result.ok(_testProposal),
          width: 400,
          height: 700,
        ),
      );
      await tester.pumpAndSettle();

      final ouiSize = tester.getSize(find.widgetWithText(FilledButton, 'Oui'));
      final nonSize = tester.getSize(
        find.widgetWithText(OutlinedButton, 'Non'),
      );

      expect(ouiSize.height, greaterThanOrEqualTo(96));
      expect(ouiSize.width, 400);
      expect(nonSize.height, greaterThanOrEqualTo(96));
      expect(nonSize.width, 400);
    },
  );

  testWidgets(
    'Oui : un seul appel, message de confirmation, boutons disparus',
    (tester) async {
      var answerCalls = 0;
      await tester.pumpWidget(
        _testHarness(
          loadProposal: ({required careRecipientId}) async =>
              Result.ok(_testProposal),
          answerProposal: ({required registrationId, required accepted}) async {
            answerCalls++;
            return Result.ok(
              ActivityProposal(
                registrationId: registrationId,
                activityTitle: _testProposal.activityTitle,
                startsAt: _testProposal.startsAt,
                endsAt: _testProposal.endsAt,
                location: _testProposal.location,
                status: RegistrationStatus.acceptee,
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
      await tester.pumpAndSettle();

      expect(answerCalls, 1);
      expect(
        find.text("C'est noté. Vous participerez à Atelier poterie."),
        findsOneWidget,
      );
      expect(find.text('Votre famille verra votre réponse.'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
    },
  );

  testWidgets(
    'double tap : deux taps sur Oui -> un seul appel, boutons désactivés pendant attente',
    (tester) async {
      var answerCalls = 0;
      final answerCompleter = Completer<Result<ActivityProposal>>();

      await tester.pumpWidget(
        _testHarness(
          loadProposal: ({required careRecipientId}) async =>
              Result.ok(_testProposal),
          answerProposal: ({required registrationId, required accepted}) {
            answerCalls++;
            return answerCompleter.future;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
      await tester.pump();

      // Second tap while busy
      await tester.tap(
        find.widgetWithText(FilledButton, 'Oui'),
        warnIfMissed: false,
      );
      await tester.pump();

      expect(answerCalls, 1);
      final ouiButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Oui'),
      );
      final nonButton = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Non'),
      );
      expect(ouiButton.onPressed, isNull);
      expect(nonButton.onPressed, isNull);
      expect(find.text('On enregistre votre réponse.'), findsOneWidget);

      answerCompleter.complete(
        Result.ok(
          ActivityProposal(
            registrationId: 'reg-1',
            activityTitle: _testProposal.activityTitle,
            startsAt: _testProposal.startsAt,
            endsAt: _testProposal.endsAt,
            location: _testProposal.location,
            status: RegistrationStatus.acceptee,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text("C'est noté. Vous participerez à Atelier poterie."),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'échec de chargement : message puis Réessayer recharge et affiche la proposition',
    (tester) async {
      var loadCalls = 0;
      await tester.pumpWidget(
        _testHarness(
          loadProposal: ({required careRecipientId}) async {
            loadCalls++;
            if (loadCalls == 1) {
              return const Result.err(
                AppError(
                  AppErrorCode.unexpected,
                  "Votre proposition n'a pas pu se charger. Réessayez.",
                ),
              );
            }
            return Result.ok(_testProposal);
          },
          answerProposal:
              ({required registrationId, required accepted}) async =>
                  Result.ok(_testProposal),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text("Votre proposition n'a pas pu se charger. Réessayez."),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Réessayer'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Réessayer'));
      await tester.pumpAndSettle();

      expect(loadCalls, 2);
      expect(find.text('Atelier poterie'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Oui'), findsOneWidget);
    },
  );

  testWidgets(
    'échec de réponse : message d\'erreur, proposition toujours affichée, boutons actifs',
    (tester) async {
      await tester.pumpWidget(
        _testHarness(
          loadProposal: ({required careRecipientId}) async =>
              Result.ok(_testProposal),
          answerProposal:
              ({required registrationId, required accepted}) async =>
                  const Result.err(
                    AppError(
                      AppErrorCode.unexpected,
                      "Votre réponse n'a pas pu être enregistrée. Réessayez.",
                    ),
                  ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
      await tester.pumpAndSettle();

      expect(
        find.text("Votre réponse n'a pas pu être enregistrée. Réessayez."),
        findsOneWidget,
      );
      expect(find.text('Atelier poterie'), findsOneWidget);
      final ouiButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Oui'),
      );
      final nonButton = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Non'),
      );
      expect(ouiButton.onPressed, isNotNull);
      expect(nonButton.onPressed, isNotNull);
    },
  );

  testWidgets('aucune proposition : phrase d\'attente, aucun bouton', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testHarness(
        loadProposal: ({required careRecipientId}) async =>
            const Result.ok(null),
        answerProposal: ({required registrationId, required accepted}) async =>
            Result.ok(_testProposal),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Aucune activité proposée pour le moment.'),
      findsOneWidget,
    );
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets(
    'réponse déjà donnée : le repository rend refusee alors qu\'on a tapé Oui -> état réel affiché',
    (tester) async {
      await tester.pumpWidget(
        _testHarness(
          loadProposal: ({required careRecipientId}) async =>
              Result.ok(_testProposal),
          answerProposal:
              ({required registrationId, required accepted}) async => Result.ok(
                ActivityProposal(
                  registrationId: registrationId,
                  activityTitle: _testProposal.activityTitle,
                  startsAt: _testProposal.startsAt,
                  endsAt: _testProposal.endsAt,
                  location: _testProposal.location,
                  status: RegistrationStatus.refusee,
                ),
              ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
      await tester.pumpAndSettle();

      expect(
        find.text("C'est noté. Vous ne participerez pas à Atelier poterie."),
        findsOneWidget,
      );
    },
  );

  group('hauteur dans une colonne qui défile (#310)', () {
    Widget scrolling(LoadProposal load) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProposalPanel(
            careRecipientId: 'cr-1',
            loadProposal: load,
            answerProposal:
                ({required registrationId, required accepted}) async =>
                    Result.ok(_testProposal),
          ),
        ),
      ),
    );

    testWidgets('sans proposition, le panneau prend la hauteur de sa phrase', (
      tester,
    ) async {
      await tester.pumpWidget(
        scrolling(({required careRecipientId}) async => const Result.ok(null)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Aucune activité proposée pour le moment.'),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(ProposalPanel)).height, lessThan(200));
    });

    testWidgets('avec une proposition, le panneau garde 340 px', (
      tester,
    ) async {
      await tester.pumpWidget(
        scrolling(({required careRecipientId}) async => Result.ok(_testProposal)),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(ProposalPanel)).height, 340);
      expect(find.widgetWithText(FilledButton, 'Oui'), findsOneWidget);
    });
  });

  for (final (accepted, status, message) in [
    (
      true,
      RegistrationStatus.acceptee,
      "C'est noté. Vous recevrez la visite de Marie.",
    ),
    (
      false,
      RegistrationStatus.refusee,
      "C'est noté. Vous ne recevrez pas la visite de Marie.",
    ),
  ]) {
    testWidgets(
      'une visite répondue (${status.name}) : on parle de la visite, '
      'pas de participer à « Visite de Marie »',
      (tester) async {
        final visit = ActivityProposal(
          registrationId: 'reg-v',
          activityTitle: 'Visite de Marie',
          startsAt: DateTime(2026, 12, 10, 15),
          endsAt: DateTime(2026, 12, 10, 16),
          location: '',
          status: RegistrationStatus.proposee,
          isVisit: true,
        );
        await tester.pumpWidget(
          _testHarness(
            loadProposal: ({required careRecipientId}) async => Result.ok(visit),
            answerProposal:
                ({required registrationId, required accepted}) async =>
                    Result.ok(
                      ActivityProposal(
                        registrationId: registrationId,
                        activityTitle: visit.activityTitle,
                        startsAt: visit.startsAt,
                        endsAt: visit.endsAt,
                        location: visit.location,
                        status: status,
                        isVisit: true,
                      ),
                    ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          accepted
              ? find.widgetWithText(FilledButton, 'Oui')
              : find.widgetWithText(OutlinedButton, 'Non'),
        );
        await tester.pumpAndSettle();

        expect(find.text(message), findsOneWidget);
        expect(find.textContaining('participerez'), findsNothing);
      },
    );
  }
}
