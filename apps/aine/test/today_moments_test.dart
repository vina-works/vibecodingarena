import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_aine/today_moments.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';

AgendaEntry _entry(String title, int hour, [int minute = 0]) => AgendaEntry(
  registrationId: 'inscription-$title',
  title: title,
  startsAt: DateTime(2026, 12, 5, hour, minute),
  endsAt: DateTime(2026, 12, 5, hour + 1),
  location: null,
  isVisit: true,
);

Future<void> _pump(WidgetTester tester, ListTodayAgenda agenda) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSimoneTheme(taille: SimoneTaille.senior),
      home: Scaffold(
        body: SingleChildScrollView(
          child: TodayMoments(careRecipientId: 'proche-1', listTodayAgenda: agenda),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("les moments du jour s'affichent sous « Aujourd'hui », heure puis titre", (
    tester,
  ) async {
    String? askedFor;
    await _pump(tester, ({required String careRecipientId}) async {
      askedFor = careRecipientId;
      return Result.ok([_entry('Visite de Massi', 15), _entry('Atelier jardin', 18, 30)]);
    });

    expect(askedFor, 'proche-1');
    expect(find.text("Aujourd'hui"), findsOneWidget);
    expect(find.text('15 h'), findsOneWidget);
    expect(find.text('Visite de Massi'), findsOneWidget);
    expect(find.text('18 h 30'), findsOneWidget);
    expect(find.text('Atelier jardin'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('15 h')).dy,
      lessThan(tester.getTopLeft(find.text('18 h 30')).dy),
    );
    expect(
      tester.getTopLeft(find.text('15 h')).dx,
      lessThan(tester.getTopLeft(find.text('Visite de Massi')).dx),
    );
  });

  testWidgets("le titre « Aujourd'hui » est annoncé comme un titre", (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, ({required String careRecipientId}) async {
      return Result.ok([_entry('Visite de Massi', 15)]);
    });

    expect(
      tester.getSemantics(find.text("Aujourd'hui")),
      matchesSemantics(label: "Aujourd'hui", isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets("un jour sans rien de prévu ne prend aucune place", (tester) async {
    await _pump(tester, ({required String careRecipientId}) async => const Result.ok([]));

    expect(find.text("Aujourd'hui"), findsNothing);
    expect(tester.getSize(find.byType(TodayMoments)).height, 0);
  });

  testWidgets('pendant le chargement, rien ne saute à l\'écran', (tester) async {
    final pending = Completer<Result<List<AgendaEntry>>>();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSimoneTheme(taille: SimoneTaille.senior),
        home: Scaffold(
          body: TodayMoments(
            careRecipientId: 'proche-1',
            listTodayAgenda: ({required String careRecipientId}) => pending.future,
          ),
        ),
      ),
    );
    expect(find.text("Aujourd'hui"), findsNothing);
    pending.complete(const Result.ok([]));
    await tester.pumpAndSettle();
  });

  testWidgets('une journée qui ne se charge pas le dit, au vouvoiement', (tester) async {
    await _pump(
      tester,
      ({required String careRecipientId}) async =>
          const Result.err(AppError(AppErrorCode.unexpected, 'Ta journée a planté.')),
    );

    expect(find.text("Votre journée n'a pas pu se charger."), findsOneWidget);
    expect(find.text('Ta journée a planté.'), findsNothing);
  });

  testWidgets("au retour dans l'app, la liste se relit", (tester) async {
    var calls = 0;
    await _pump(tester, ({required String careRecipientId}) async {
      calls++;
      return Result.ok(calls == 1 ? [_entry('Visite de Massi', 15)] : [_entry('Loto', 16)]);
    });
    expect(find.text('Visite de Massi'), findsOneWidget);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();

    expect(find.text('Loto'), findsOneWidget);
    expect(find.text('Visite de Massi'), findsNothing);
  });

  testWidgets('à minuit, une réponse de la veille ne remplace pas le nouveau jour', (tester) async {
    final oldDay = Completer<Result<List<AgendaEntry>>>();
    var now = DateTime(2026, 12, 5, 23, 59);
    final nextDay = _entry('Loto', 16);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayMoments(
            careRecipientId: 'proche-1',
            now: () => now,
            listTodayAgenda: ({required careRecipientId}) =>
                now.day == 5 ? oldDay.future : Future.value(Result.ok([nextDay])),
          ),
        ),
      ),
    );

    now = DateTime(2026, 12, 6);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Loto'), findsOneWidget);

    oldDay.complete(Result.ok([_entry('Visite de Massi', 15)]));
    await tester.pumpAndSettle();
    expect(find.text('Loto'), findsOneWidget);
    expect(find.text('Visite de Massi'), findsNothing);
  });

  testWidgets('à minuit, la liste se relit pour le nouveau jour', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSimoneTheme(taille: SimoneTaille.senior),
        home: Scaffold(
          body: TodayMoments(
            careRecipientId: 'proche-1',
            now: () => DateTime(2026, 12, 5, 23, 59),
            listTodayAgenda: ({required String careRecipientId}) async {
              calls++;
              return Result.ok(calls == 1 ? [_entry('Visite de Massi', 15)] : const []);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Visite de Massi'), findsOneWidget);

    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('Visite de Massi'), findsNothing);
  });
}
