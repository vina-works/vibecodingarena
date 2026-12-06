import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/list_journal_entries.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

JournalEntry _entry(String id, int day, int publishedDay, int hour) =>
    JournalEntry(
      id: id,
      careRecipientId: 'proche-1',
      content: id,
      entryDate: DateTime(2026, 12, day),
      createdAt: DateTime.utc(2026, 12, publishedDay, hour),
    );

Future<Result<List<JournalEntry>>> _list(
  FakeJournalRepository repo, [
  String id = 'proche-1',
]) => makeListJournalEntries(repository: repo)(careRecipientId: id);

List<String> _ids(Result<List<JournalEntry>> r) => r.when(
  ok: (es) => [for (final e in es) e.id],
  err: (e) => fail('erreur inattendue : $e'),
);

void main() {
  test(
    'met le jour le plus récent en haut, puis la publication la plus récente',
    () async {
      final repo = FakeJournalRepository(
        Result.ok([
          _entry('lundi', 1, 4, 18),
          _entry('mardi-matin', 2, 2, 9),
          _entry('mardi-soir', 2, 2, 19),
          _entry('mercredi', 3, 3, 8),
          _entry('mercredi-bis', 3, 3, 8),
        ]),
      );

      // Le jour fait foi : « lundi », publié en dernier, reste en bas. À égalité, l'ordre reçu.
      expect(_ids(await _list(repo)), [
        'mercredi',
        'mercredi-bis',
        'mardi-soir',
        'mardi-matin',
        'lundi',
      ]);
      expect(repo.lastCareRecipientId, 'proche-1');
    },
  );

  test('rend une liste vide quand le journal est vide', () async {
    expect(
      _ids(await _list(FakeJournalRepository(const Result.ok([])))),
      isEmpty,
    );
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(
      AppErrorCode.unexpected,
      "Le journal n'a pas pu se charger. Réessaie.",
    );
    final res = await _list(FakeJournalRepository(const Result.err(error)));
    expect(res.when(ok: (_) => null, err: (e) => e), same(error));
  });

  test('refuse une personne aidée vide sans appeler le repository', () async {
    final repo = FakeJournalRepository(const Result.ok([]));
    final res = await _list(repo, '  ');
    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );
    expect(repo.calls, 0);
  });
}
