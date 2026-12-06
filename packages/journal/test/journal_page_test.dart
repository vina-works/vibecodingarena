import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/list_journal_entries.dart';
import 'package:vca_journal/src/presentation/journal_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

typedef _Answer = Result<List<JournalEntry>>;

Widget _app(ListJournalEntries list, {String careRecipientId = 'proche-1'}) =>
    MaterialApp(
      home: Scaffold(
        body: JournalPage(
          careRecipientId: careRecipientId,
          listJournalEntries: list,
        ),
      ),
    );

ListJournalEntries _listing(_Answer answer) =>
    makeListJournalEntries(repository: FakeJournalRepository(answer));

JournalEntry _entry(
  String content,
  int day, {
  String? mood,
  String? meal,
  String who = 'proche-1',
}) => JournalEntry(
  id: content,
  careRecipientId: who,
  content: content,
  mood: mood,
  meal: meal,
  entryDate: DateTime(2026, 12, day),
  createdAt: DateTime.utc(2026, 12, day, 12),
);

void main() {
  testWidgets(
    'affiche les entrées, la plus récente en haut, humeur et repas si renseignés',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _listing(
            Result.ok([
              _entry('Atelier peinture.', 3),
              _entry(
                'Promenade au jardin.',
                5,
                mood: 'Joyeuse',
                meal: 'A tout mangé',
              ),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      List<String?> textsOf(int tile) => [
        for (final t in tester.widgetList<Text>(
          find.descendant(
            of: find.byType(ListTile).at(tile),
            matching: find.byType(Text),
          ),
        ))
          t.data,
      ];
      expect(textsOf(0), [
        'Le 5 décembre 2026',
        'Promenade au jardin.',
        'Humeur : Joyeuse',
        'Repas : A tout mangé',
      ]);
      // Sans humeur ni repas, l'entrée n'affiche que sa date et son contenu.
      expect(textsOf(1), ['Le 3 décembre 2026', 'Atelier peinture.']);
    },
  );

  testWidgets('le dit en une phrase quand le journal est vide', (tester) async {
    await tester.pumpWidget(_app(_listing(const Result.ok([]))));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "Pas de nouvelle pour l'instant. Si ton proche est dans un EHPAD, ses nouvelles apparaîtront ici.",
      ),
      findsOneWidget,
    );
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('montre le chargement, puis l\'erreur en phrase, et réessaie', (
    tester,
  ) async {
    var calls = 0;
    var answer = Completer<_Answer>();
    Future<_Answer> list({required String careRecipientId}) {
      calls++;
      return answer.future;
    }

    await tester.pumpWidget(_app(list));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    answer.complete(
      const Result.err(AppError(AppErrorCode.unexpected, 'Pas de réseau.')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pas de réseau.'), findsOneWidget);
    answer = Completer();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    answer.complete(Result.ok([_entry('Atelier peinture.', 3)]));
    await tester.pumpAndSettle();
    expect(find.text('Atelier peinture.'), findsOneWidget);
  });

  testWidgets(
    'recharge quand le proche change, sans afficher l\'ancienne réponse',
    (tester) async {
      final pending = <String, Completer<_Answer>>{};
      Future<_Answer> list({required String careRecipientId}) =>
          (pending[careRecipientId] = Completer()).future;
      await tester.pumpWidget(_app(list, careRecipientId: 'proche-1'));
      await tester.pumpWidget(_app(list, careRecipientId: 'proche-2'));
      expect(pending.keys, ['proche-1', 'proche-2']);
      pending['proche-2']!.complete(
        Result.ok([_entry('Nouvelle de proche-2', 5, who: 'proche-2')]),
      );
      await tester.pumpAndSettle();
      pending['proche-1']!.complete(
        Result.ok([_entry('Nouvelle de proche-1', 5)]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle de proche-2'), findsOneWidget);
      expect(find.text('Nouvelle de proche-1'), findsNothing);
    },
  );
}
