import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/entities/elder_journal.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/repositories/elder_journal_repository.dart';
import 'package:vca_journal/src/domain/usecases/load_elder_journal.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeElderJournalRepo implements ElderJournalRepository {
  _FakeElderJournalRepo(this.result);

  Result<ElderJournal> result;
  int calls = 0;
  String? lastCareRecipientId;

  @override
  Future<Result<ElderJournal>> loadElderJournal({
    required String careRecipientId,
  }) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    return result;
  }
}

JournalEntry _entry({
  required String id,
  required DateTime date,
  required DateTime createdAt,
}) => JournalEntry(
  id: id,
  careRecipientId: 'cr-1',
  content: 'Contenu $id',
  entryDate: date,
  createdAt: createdAt,
);

void main() {
  test(
    'identifiant vide renvoie une erreur de validation sans appeler le repository',
    () async {
      final repo = _FakeElderJournalRepo(
        const Result.ok(ElderJournal(organizationName: 'EHPAD', entries: [])),
      );
      final load = makeLoadElderJournal(repository: repo);

      final res = await load(careRecipientId: '   ');

      expect(repo.calls, 0);
      res.when(
        ok: (_) => fail('devrait échouer'),
        err: (e) {
          expect(e.code, AppErrorCode.validation);
          expect(
            e.message,
            "Votre compte n'est pas encore relié à votre fiche.",
          );
        },
      );
    },
  );

  test('transmet l\'identifiant et rend le nom de l\'établissement', () async {
    final repo = _FakeElderJournalRepo(
      const Result.ok(
        ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: []),
      ),
    );
    final load = makeLoadElderJournal(repository: repo);

    final res = await load(careRecipientId: 'cr-42');

    expect(repo.calls, 1);
    expect(repo.lastCareRecipientId, 'cr-42');
    res.when(
      ok: (journal) => expect(journal.organizationName, 'EHPAD des Tilleuls'),
      err: (e) => fail('succès attendu: ${e.message}'),
    );
  });

  test(
    'trie les entrées la plus récente en haut (jour puis publication)',
    () async {
      final e1 = _entry(
        id: 'e1',
        date: DateTime(2026, 12, 1),
        createdAt: DateTime.utc(2026, 12, 1, 10),
      );
      final e2 = _entry(
        id: 'e2',
        date: DateTime(2026, 12, 5),
        createdAt: DateTime.utc(2026, 12, 5, 8),
      );
      final e3 = _entry(
        id: 'e3',
        date: DateTime(2026, 12, 5),
        createdAt: DateTime.utc(2026, 12, 5, 14),
      );

      final repo = _FakeElderJournalRepo(
        Result.ok(
          ElderJournal(organizationName: 'EHPAD', entries: [e1, e2, e3]),
        ),
      );
      final load = makeLoadElderJournal(repository: repo);

      final res = await load(careRecipientId: 'cr-1');

      res.when(
        ok: (journal) {
          expect(journal.entries.map((e) => e.id).toList(), ['e3', 'e2', 'e1']);
        },
        err: (e) => fail('succès attendu: ${e.message}'),
      );
    },
  );

  test('propage l\'erreur du repository', () async {
    const error = AppError(
      AppErrorCode.forbidden,
      "Vous n'avez pas accès aux nouvelles.",
    );
    final repo = _FakeElderJournalRepo(const Result.err(error));
    final load = makeLoadElderJournal(repository: repo);

    final res = await load(careRecipientId: 'cr-1');

    expect(repo.calls, 1);
    res.when(
      ok: (_) => fail('devrait échouer'),
      err: (e) {
        expect(e.code, AppErrorCode.forbidden);
        expect(e.message, error.message);
      },
    );
  });

  test('journal vide renvoie une liste vide', () async {
    final repo = _FakeElderJournalRepo(
      const Result.ok(ElderJournal(organizationName: null, entries: [])),
    );
    final load = makeLoadElderJournal(repository: repo);

    final res = await load(careRecipientId: 'cr-1');

    res.when(
      ok: (journal) {
        expect(journal.organizationName, isNull);
        expect(journal.entries, isEmpty);
      },
      err: (e) => fail('succès attendu: ${e.message}'),
    );
  });
}
