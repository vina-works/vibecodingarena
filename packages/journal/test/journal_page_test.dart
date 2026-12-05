import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/list_journal_entries.dart';
import 'package:vca_journal/src/presentation/journal_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

Widget _app(ListJournalEntries list, {String careRecipientId = 'proche-1'}) => MaterialApp(
      home: Scaffold(
        body: JournalPage(careRecipientId: careRecipientId, listJournalEntries: list),
      ),
    );

ListJournalEntries _listing(Result<List<JournalEntry>> result) =>
    makeListJournalEntries(repository: FakeJournalRepository(result));

JournalEntry _entry(
  String content,
  DateTime entryDate, {
  String? mood,
  String? meal,
  String careRecipientId = 'proche-1',
}) =>
    JournalEntry(
      id: content,
      careRecipientId: careRecipientId,
      content: content,
      entryDate: entryDate,
      createdAt: DateTime.utc(2026, 12, 5, 12),
      mood: mood,
      meal: meal,
    );

void main() {
  testWidgets('affiche les entrées, la plus récente en haut, avec humeur et repas', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok([
      _entry('Atelier peinture.', DateTime(2026, 12, 3)),
      _entry('Belle promenade au jardin.', DateTime(2026, 12, 5),
          mood: 'Joyeuse', meal: 'A tout mangé'),
    ]))));
    await tester.pumpAndSettle();

    final dates = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(dates, ['Le 5 décembre 2026', 'Le 3 décembre 2026']);
    expect(find.text('Belle promenade au jardin.'), findsOneWidget);
    expect(find.text('Humeur : Joyeuse'), findsOneWidget);
    expect(find.text('Repas : A tout mangé'), findsOneWidget);
  });

  testWidgets('n\'affiche ni humeur ni repas quand ils ne sont pas renseignés', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok([
      _entry('Atelier peinture.', DateTime(2026, 12, 3)),
    ]))));
    await tester.pumpAndSettle();

    expect(find.text('Atelier peinture.'), findsOneWidget);
    expect(find.textContaining('Humeur'), findsNothing);
    expect(find.textContaining('Repas'), findsNothing);
  });

  testWidgets('le dit en une phrase quand le journal est vide', (tester) async {
    await tester.pumpWidget(_app(_listing(const Result.ok([]))));
    await tester.pumpAndSettle();

    expect(find.text("L'EHPAD n'a encore rien publié sur ce proche."), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('montre le chargement, puis l\'erreur en phrase, et réessaie', (tester) async {
    var calls = 0;
    var answer = Completer<Result<List<JournalEntry>>>();
    Future<Result<List<JournalEntry>>> list({required String careRecipientId}) {
      calls++;
      return answer.future;
    }

    await tester.pumpWidget(_app(list));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.err(
      AppError(AppErrorCode.unexpected, "Le journal n'a pas pu se charger. Réessaie."),
    ));
    await tester.pumpAndSettle();
    expect(find.text("Le journal n'a pas pu se charger. Réessaie."), findsOneWidget);

    answer = Completer();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(Result.ok([_entry('Atelier peinture.', DateTime(2026, 12, 3))]));
    await tester.pumpAndSettle();
    expect(find.text('Atelier peinture.'), findsOneWidget);
  });

  testWidgets('recharge quand le proche change, sans afficher l\'ancienne réponse', (tester) async {
    final pending = <String, Completer<Result<List<JournalEntry>>>>{};
    Future<Result<List<JournalEntry>>> list({required String careRecipientId}) =>
        (pending[careRecipientId] = Completer()).future;
    JournalEntry entryOf(String id) =>
        _entry('Nouvelle de $id', DateTime(2026, 12, 5), careRecipientId: id);

    await tester.pumpWidget(_app(list, careRecipientId: 'proche-1'));
    await tester.pumpWidget(_app(list, careRecipientId: 'proche-2'));
    expect(pending.keys, ['proche-1', 'proche-2']);

    pending['proche-2']!.complete(Result.ok([entryOf('proche-2')]));
    await tester.pumpAndSettle();
    pending['proche-1']!.complete(Result.ok([entryOf('proche-1')]));
    await tester.pumpAndSettle();

    expect(find.text('Nouvelle de proche-2'), findsOneWidget);
    expect(find.text('Nouvelle de proche-1'), findsNothing);
  });
}
