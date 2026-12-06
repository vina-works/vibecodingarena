import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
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

Widget _harness(ListUpcomingVisits list, {double width = 400}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: SizedBox(
        width: width,
        child: UpcomingVisitsCard(
          careRecipientId: 'cr-1',
          listUpcomingVisits: list,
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
}
