import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';

UpcomingVisit _visit(
  String id,
  String title,
  DateTime startsAt, {
  String location = '',
}) => UpcomingVisit(
  registrationId: id,
  title: title,
  startsAt: startsAt,
  endsAt: startsAt.add(const Duration(hours: 1)),
  location: location,
);

Widget _harness(
  ListUpcomingVisits list, {
  double width = 400,
  CancelVisit? cancelVisit,
}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: SizedBox(
        width: width,
        child: UpcomingVisitsCard(
          careRecipientId: 'cr-1',
          listUpcomingVisits: list,
          cancelVisit: cancelVisit,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('chargement : un indicateur étiqueté, aucun bouton', (
    tester,
  ) async {
    final pending = Completer<Result<List<UpcomingVisit>>>();
    await tester.pumpWidget(
      _harness(({required careRecipientId}) => pending.future),
    );

    expect(find.bySemanticsLabel('Chargement de vos visites'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets(
    'une visite : le jour, l\'heure et le prénom du visiteur, sans bouton',
    (tester) async {
      await tester.pumpWidget(
        _harness(
          ({required careRecipientId}) async => Result.ok([
            // jeudi 10 décembre 2026
            _visit('r1', 'Visite de Bob', DateTime(2026, 12, 10, 15)),
          ]),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Prochaines visites'), findsOneWidget);
      expect(find.text('Visite de Bob'), findsOneWidget);
      expect(find.text('jeudi 10 décembre à 15 h'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    "l'heure avec des minutes s'écrit « 15 h 30 » et le lieu d'une structure se lit",
    (tester) async {
      await tester.pumpWidget(
        _harness(
          ({required careRecipientId}) async => Result.ok([
            _visit(
              'r1',
              'Visite de Cléo',
              DateTime(2026, 12, 11, 9, 5),
              location: 'Salon vert',
            ),
          ]),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('vendredi 11 décembre à 9 h 05'), findsOneWidget);
      expect(find.text('Salon vert'), findsOneWidget);
    },
  );

  testWidgets('le premier du mois est écrit « 1er »', (tester) async {
    await tester.pumpWidget(
      _harness(
        ({required careRecipientId}) async => Result.ok([
          // mardi 1er décembre 2026
          _visit('r1', 'Visite de Bob', DateTime(2026, 12, 1, 15)),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('mardi 1er décembre à 15 h'), findsOneWidget);
  });

  testWidgets('plusieurs visites : dans l\'ordre reçu, chacune sur sa ligne', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        ({required careRecipientId}) async => Result.ok([
          _visit('r1', 'Visite de Ada', DateTime(2026, 12, 7, 10)),
          _visit('r2', 'Visite de Bob', DateTime(2026, 12, 8, 10)),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    final ada = tester.getTopLeft(find.text('Visite de Ada')).dy;
    final bob = tester.getTopLeft(find.text('Visite de Bob')).dy;
    expect(ada, lessThan(bob));
  });

  testWidgets('aucune visite : la carte disparait, sans titre ni phrase', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(({required careRecipientId}) async => const Result.ok([])),
    );
    await tester.pumpAndSettle();

    expect(find.text('Prochaines visites'), findsNothing);
    expect(find.textContaining('Aucune visite'), findsNothing);
    expect(tester.getSize(find.byType(UpcomingVisitsCard)).height, 0);
  });

  testWidgets(
    "échec : la phrase du repository et un bouton Réessayer qui relit",
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _harness(({required careRecipientId}) async {
          calls++;
          return calls == 1
              ? const Result.err(
                  AppError(
                    AppErrorCode.unexpected,
                    "Vos visites n'ont pas pu se charger. Réessayez.",
                  ),
                )
              : Result.ok([
                  _visit('r1', 'Visite de Bob', DateTime(2026, 12, 10, 15)),
                ]);
        }),
      );
      await tester.pumpAndSettle();

      expect(
        find.text("Vos visites n'ont pas pu se charger. Réessayez."),
        findsOneWidget,
      );
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.text('Visite de Bob'), findsOneWidget);
      expect(find.text('Réessayer'), findsNothing);
    },
  );

  testWidgets('texte à 200 % sur 320 px : rien ne déborde', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 568),
          textScaler: TextScaler.linear(2),
        ),
        child: _harness(
          ({required careRecipientId}) async => Result.ok([
            _visit(
              'r1',
              'Visite de Marie-Madeleine',
              DateTime(2026, 12, 10, 15, 30),
              location: 'Maison de quartier des Lilas',
            ),
          ]),
          width: 320,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Visite de Marie-Madeleine'), findsOneWidget);
  });

  group("annuler une visite", () {
    final bob = _visit('r1', 'Visite de Bob', DateTime(2026, 12, 10, 15));

    testWidgets("sans use case d'annulation, aucun bouton n'est proposé", (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(({required careRecipientId}) async => Result.ok([bob])),
      );
      await tester.pumpAndSettle();

      expect(find.text('Annuler la visite'), findsNothing);
    });

    testWidgets(
      'un bouton, une confirmation : la visite part puis la liste se relit',
      (tester) async {
        final cancelled = <String>[];
        var listed = 0;
        await tester.pumpWidget(
          _harness(
            ({required careRecipientId}) async {
              listed++;
              return Result.ok(listed == 1 ? [bob] : const []);
            },
            cancelVisit: ({required registrationId}) async {
              cancelled.add(registrationId);
              return const Result.ok(null);
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Annuler la visite'));
        await tester.pumpAndSettle();

        // La confirmation tient en une question courte, et nomme la visite et
        // le jour dans son texte.
        expect(find.text('Annuler cette visite ?'), findsOneWidget);
        expect(
          find.text('Visite de Bob, jeudi 10 décembre à 15 h.'),
          findsOneWidget,
        );
        expect(cancelled, isEmpty);

        await tester.tap(find.text('Oui, annuler'));
        await tester.pumpAndSettle();

        expect(cancelled, ['r1']);
        expect(listed, 2);
        expect(find.text('Visite de Bob'), findsNothing);
      },
    );

    testWidgets("« Garder la visite » ne l'annule pas", (tester) async {
      var cancelCalls = 0;
      await tester.pumpWidget(
        _harness(
          ({required careRecipientId}) async => Result.ok([bob]),
          cancelVisit: ({required registrationId}) async {
            cancelCalls++;
            return const Result.ok(null);
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Annuler la visite'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Garder la visite'));
      await tester.pumpAndSettle();

      expect(cancelCalls, 0);
      expect(find.text('Visite de Bob'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    for (final (code, message) in [
      (AppErrorCode.validation, 'Cette visite est déjà passée.'),
      (AppErrorCode.notFound, "Cette visite n'existe plus."),
    ]) {
      testWidgets(
        'un refus « $message » : la liste se relit et la visite disparaît',
        (tester) async {
          var listed = 0;
          await tester.pumpWidget(
            _harness(
              ({required careRecipientId}) async {
                listed++;
                return Result.ok(listed == 1 ? [bob] : const []);
              },
              cancelVisit: ({required registrationId}) async =>
                  Result.err(AppError(code, message)),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Annuler la visite'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Oui, annuler'));
          await tester.pumpAndSettle();

          // La visite périmée ne reste pas affichée avec son bouton.
          expect(listed, 2);
          expect(find.text('Visite de Bob'), findsNothing);
          expect(find.text('Annuler la visite'), findsNothing);
        },
      );
    }

    testWidgets(
      "un refus qui ne dit rien de la visite : sa phrase s'affiche et la visite reste",
      (tester) async {
        var listed = 0;
        await tester.pumpWidget(
          _harness(
            ({required careRecipientId}) async {
              listed++;
              return Result.ok([bob]);
            },
            cancelVisit: ({required registrationId}) async => const Result.err(
              AppError(
                AppErrorCode.unexpected,
                "L'annulation n'a pas pu se faire. Réessayez.",
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Annuler la visite'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Oui, annuler'));
        await tester.pumpAndSettle();

        expect(
          find.text("L'annulation n'a pas pu se faire. Réessayez."),
          findsOneWidget,
        );
        expect(find.text('Visite de Bob'), findsOneWidget);
        expect(listed, 1);
      },
    );

    testWidgets(
      'la confirmation reste atteignable à 200 % de texte sur 320 px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final long = _visit(
          'r1',
          'Visite de Marie-Madeleine',
          DateTime(2026, 12, 10, 15),
        );
        var cancelCalls = 0;
        // Le thème de l'app Aîné : gabarit senior, boutons à 26 px. Avec le thème
        // par défaut (boutons à 14 px), le défaut ne se voyait pas.
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSimoneTheme(taille: SimoneTaille.senior),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: UpcomingVisitsCard(
                  careRecipientId: 'cr-1',
                  listUpcomingVisits: ({required careRecipientId}) async =>
                      Result.ok([long]),
                  cancelVisit: ({required registrationId}) async {
                    cancelCalls++;
                    return const Result.ok(null);
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Annuler la visite'));
        await tester.tap(find.text('Annuler la visite'));
        await tester.pumpAndSettle();

        // Aucun débordement, et « Oui, annuler » se rejoint en faisant défiler
        // la confirmation.
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Oui, annuler'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Oui, annuler'));
        await tester.pumpAndSettle();
        expect(cancelCalls, 1);
      },
    );

    testWidgets(
      "un lecteur d'écran sait quelle visite chaque bouton annule",
      (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          _harness(
            ({required careRecipientId}) async => Result.ok([
              bob,
              _visit('r2', 'Visite de Ada', DateTime(2026, 12, 12, 10)),
            ]),
            cancelVisit: ({required registrationId}) async =>
                const Result.ok(null),
          ),
        );
        await tester.pumpAndSettle();

        // Chaque bouton porte le titre et le créneau de sa visite.
        final second = tester.getSemantics(find.byType(FilledButton).at(1));
        expect(second.label, contains('Visite de Ada'));
        expect(second.label, contains('samedi 12 décembre à 10 h'));
        expect(second.label, contains('Annuler la visite'));
        expect(second.label, isNot(contains('Visite de Bob')));
        // L'étiquette ne retire pas l'action : un lecteur d'écran active le bouton.
        expect(
          second.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );
        handle.dispose();
      },
    );

    testWidgets(
      'un changement de personne pendant l\'envoi ne bloque pas les boutons',
      (tester) async {
        final pending = Completer<Result<void>>();
        final id = ValueNotifier('cr-1');
        addTearDown(id.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ValueListenableBuilder<String>(
                  valueListenable: id,
                  builder: (context, value, _) => UpcomingVisitsCard(
                    careRecipientId: value,
                    listUpcomingVisits: ({required careRecipientId}) async =>
                        Result.ok([bob]),
                    cancelVisit: ({required registrationId}) => pending.future,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Annuler la visite'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Oui, annuler'));
        await tester.pump();

        id.value = 'cr-2';
        await tester.pumpAndSettle();
        pending.complete(const Result.ok(null));
        await tester.pumpAndSettle();

        final button = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Annuler la visite'),
        );
        expect(button.onPressed, isNotNull);
      },
    );

    testWidgets("pendant l'envoi, le bouton ne part pas deux fois", (
      tester,
    ) async {
      final pending = Completer<Result<void>>();
      var cancelCalls = 0;
      await tester.pumpWidget(
        _harness(
          ({required careRecipientId}) async => Result.ok([bob]),
          cancelVisit: ({required registrationId}) {
            cancelCalls++;
            return pending.future;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Annuler la visite'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oui, annuler'));
      await tester.pump();

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Annuler la visite'),
      );
      expect(button.onPressed, isNull);
      expect(cancelCalls, 1);
      pending.complete(const Result.ok(null));
      await tester.pumpAndSettle();
    });

    testWidgets(
      "pendant l'envoi, une phrase dit que l'annulation est en cours",
      (tester) async {
        final pending = Completer<Result<void>>();
        await tester.pumpWidget(
          _harness(
            ({required careRecipientId}) async => Result.ok([bob]),
            cancelVisit: ({required registrationId}) => pending.future,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Annulation en cours…'), findsNothing);

        await tester.tap(find.text('Annuler la visite'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Oui, annuler'));
        await tester.pump();

        expect(find.text('Annulation en cours…'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Annulation en cours…')),
        matchesSemantics(label: 'Annulation en cours…', isLiveRegion: true),
      );
        pending.complete(const Result.ok(null));
        await tester.pumpAndSettle();
        expect(find.text('Annulation en cours…'), findsNothing);
      },
    );

    testWidgets(
      'une annulation réussie : la phrase « La visite est annulée. » reste, '
      "même quand il n'y a plus aucune visite",
      (tester) async {
        var listed = 0;
        await tester.pumpWidget(
          _harness(
            ({required careRecipientId}) async {
              listed++;
              return Result.ok(listed == 1 ? [bob] : const []);
            },
            cancelVisit: ({required registrationId}) async =>
                const Result.ok(null),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Annuler la visite'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Oui, annuler'));
        await tester.pumpAndSettle();

        expect(find.text('La visite est annulée.'), findsOneWidget);
        // La phrase est annoncée par le lecteur d'écran.
        expect(
          tester.getSemantics(find.text('La visite est annulée.')),
          matchesSemantics(label: 'La visite est annulée.', isLiveRegion: true),
        );
        expect(find.text('Visite de Bob'), findsNothing);
      },
    );

    testWidgets(
      "la relecture échoue après une annulation réussie : la visite reste "
      "retirée et aucune erreur de chargement n'est montrée",
      (tester) async {
        final alice = _visit(
          'r2',
          'Visite de Alice',
          DateTime(2026, 12, 11, 9),
        );
        var listed = 0;
        await tester.pumpWidget(
          _harness(
            ({required careRecipientId}) async {
              listed++;
              if (listed == 1) return Result.ok([bob, alice]);
              return const Result.err(
                AppError(
                  AppErrorCode.unexpected,
                  "Vos visites n'ont pas pu se charger.",
                ),
              );
            },
            cancelVisit: ({required registrationId}) async =>
                const Result.ok(null),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Annuler la visite').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Oui, annuler'));
        await tester.pumpAndSettle();

        expect(listed, 2);
        expect(
          find.text('Vos visites n\'ont pas pu se charger.'),
          findsNothing,
        );
        expect(find.text('Visite de Bob'), findsNothing);
        expect(find.text('Visite de Alice'), findsOneWidget);
        expect(find.text('La visite est annulée.'), findsOneWidget);
      },
    );

    testWidgets('un nouveau refus efface la phrase de la visite annulée', (
      tester,
    ) async {
      final alice = _visit('r2', 'Visite de Alice', DateTime(2026, 12, 11, 9));
      var calls = 0;
      await tester.pumpWidget(
        _harness(
          ({required careRecipientId}) async =>
              Result.ok(calls == 0 ? [bob, alice] : [alice]),
          cancelVisit: ({required registrationId}) async {
            calls++;
            if (calls == 1) return const Result.ok(null);
            return const Result.err(
              AppError(
                AppErrorCode.unexpected,
                "L'annulation n'a pas pu se faire.",
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annuler la visite').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oui, annuler'));
      await tester.pumpAndSettle();
      expect(find.text('La visite est annulée.'), findsOneWidget);

      await tester.tap(find.text('Annuler la visite'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oui, annuler'));
      await tester.pumpAndSettle();

      expect(find.text('La visite est annulée.'), findsNothing);
      expect(find.text("L'annulation n'a pas pu se faire."), findsOneWidget);
    });

    testWidgets(
      'une relecture silencieuse arrivée après un changement de personne se '
      'perd : la liste de la nouvelle personne reste',
      (tester) async {
        final reread = Completer<Result<List<UpcomingVisit>>>();
        final alice = _visit('r2', 'Visite de Alice', DateTime(2026, 12, 11, 9));
        final id = ValueNotifier('cr-1');
        addTearDown(id.dispose);
        var calls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ValueListenableBuilder<String>(
                  valueListenable: id,
                  builder: (context, value, _) => UpcomingVisitsCard(
                    careRecipientId: value,
                    listUpcomingVisits: ({required careRecipientId}) {
                      calls++;
                      if (calls == 1) return Future.value(Result.ok([bob]));
                      if (calls == 2) return reread.future;
                      return Future.value(Result.ok([alice]));
                    },
                    cancelVisit: ({required registrationId}) async =>
                        const Result.ok(null),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Annuler la visite'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Oui, annuler'));
        await tester.pump();

        id.value = 'cr-2';
        await tester.pumpAndSettle();
        reread.complete(const Result.ok([]));
        await tester.pumpAndSettle();

        expect(find.text('Visite de Alice'), findsOneWidget);
        expect(find.text('La visite est annulée.'), findsNothing);
      },
    );
  });
}
