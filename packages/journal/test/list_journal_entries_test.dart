import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/list_journal_entries.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

JournalEntry _entry(String id, DateTime entryDate, DateTime createdAt) => JournalEntry(
      id: id,
      careRecipientId: 'proche-1',
      content: 'Entrée $id',
      entryDate: entryDate,
      createdAt: createdAt,
    );

List<String> _ids(Result<List<JournalEntry>> r) => r.when(
      ok: (entries) => [for (final e in entries) e.id],
      err: (e) => fail('erreur inattendue : $e'),
    );

void main() {
  test('met le jour le plus récent en haut, puis la publication la plus récente', () async {
    final repo = FakeJournalRepository(Result.ok([
      _entry('lundi', DateTime(2026, 11, 30), DateTime.utc(2026, 12, 4, 18)),
      _entry('mardi-matin', DateTime(2026, 12, 1), DateTime.utc(2026, 12, 1, 9)),
      _entry('mardi-soir', DateTime(2026, 12, 1), DateTime.utc(2026, 12, 1, 19)),
      _entry('mercredi', DateTime(2026, 12, 2), DateTime.utc(2026, 12, 2, 8)),
    ]));

    final res = await makeListJournalEntries(repository: repo)(careRecipientId: 'proche-1');

    // Le jour fait foi : « lundi », publié en dernier, reste en bas.
    expect(_ids(res), ['mercredi', 'mardi-soir', 'mardi-matin', 'lundi']);
    expect(repo.lastCareRecipientId, 'proche-1');
  });

  test('garde l\'ordre reçu entre deux entrées identiques en date', () async {
    final day = DateTime(2026, 12, 1);
    final at = DateTime.utc(2026, 12, 1, 9);
    final repo = FakeJournalRepository(Result.ok([_entry('b', day, at), _entry('a', day, at)]));

    final res = await makeListJournalEntries(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), ['b', 'a']);
  });

  test('rend une liste vide quand le journal est vide', () async {
    final repo = FakeJournalRepository(const Result.ok([]));

    final res = await makeListJournalEntries(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), isEmpty);
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(AppErrorCode.unexpected, "Le journal n'a pas pu se charger. Réessaie.");
    final repo = FakeJournalRepository(const Result.err(error));

    final res = await makeListJournalEntries(repository: repo)(careRecipientId: 'proche-1');

    expect(res.when(ok: (_) => null, err: (e) => e), same(error));
  });

  test('refuse une personne aidée vide sans appeler le repository', () async {
    final repo = FakeJournalRepository(const Result.ok([]));

    final res = await makeListJournalEntries(repository: repo)(careRecipientId: '  ');

    expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.validation);
    expect(repo.calls, 0);
  });
}
