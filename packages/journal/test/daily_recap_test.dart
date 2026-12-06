import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/entities/daily_recap.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/get_daily_recap.dart';
import 'package:vca_journal/src/domain/usecases/list_journal_entries.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

JournalEntry _entry(String id, DateTime entryDate, DateTime createdAt) =>
    JournalEntry(
      id: id,
      careRecipientId: 'proche-1',
      content: id,
      entryDate: entryDate,
      createdAt: createdAt,
    );

Future<Result<DailyRecap>> _get(
  FakeJournalRepository repo,
  DateTime day, {
  String careRecipientId = 'proche-1',
}) => makeGetDailyRecap(listEntries: makeListJournalEntries(repository: repo))(
  careRecipientId: careRecipientId,
  day: day,
);

void main() {
  test('ne garde que le jour demandé, dans l\'ordre du journal', () async {
    final day = DateTime(2026, 12, 6, 18, 30);
    final repo = FakeJournalRepository(
      Result.ok([
        _entry('hier', DateTime(2026, 12, 5), DateTime.utc(2026, 12, 5, 12)),
        _entry('matin', DateTime(2026, 12, 6), DateTime.utc(2026, 12, 6, 8)),
        _entry('soir', DateTime(2026, 12, 6), DateTime.utc(2026, 12, 6, 18)),
        _entry('demain', DateTime(2026, 12, 7), DateTime.utc(2026, 12, 7, 8)),
      ]),
    );

    final recap = (await _get(repo, day)).when(
      ok: (value) => value,
      err: (error) => fail('erreur inattendue : ${error.message}'),
    );

    expect(recap.careRecipientId, 'proche-1');
    expect(recap.entries.map((entry) => entry.id), ['soir', 'matin']);
    expect(recap.day, DateTime(2026, 12, 6));
    expect(recap.isEmpty, isFalse);
  });

  test('rend un récap vide et normalise le jour à minuit', () async {
    final repo = FakeJournalRepository(
      Result.ok([
        _entry('hier', DateTime(2026, 12, 5), DateTime.utc(2026, 12, 5, 12)),
      ]),
    );

    final recap = (await _get(repo, DateTime(2026, 12, 6, 23, 59))).when(
      ok: (value) => value,
      err: (error) => fail('erreur inattendue : ${error.message}'),
    );

    expect(recap.entries, isEmpty);
    expect(recap.isEmpty, isTrue);
    expect(recap.day, DateTime(2026, 12, 6));
  });

  test('propage l\'erreur du repository sans la transformer', () async {
    const error = AppError(
      AppErrorCode.unexpected,
      "Le journal n'a pas pu se charger. Réessaie.",
    );
    final repo = FakeJournalRepository(const Result.err(error));

    final result = await _get(repo, DateTime(2026, 12, 6));

    expect(result.when(ok: (_) => null, err: (error) => error), same(error));
  });

  test('refuse un identifiant vide sans appeler le repository', () async {
    final repo = FakeJournalRepository(const Result.ok([]));

    final result = await _get(
      repo,
      DateTime(2026, 12, 6),
      careRecipientId: '  ',
    );

    expect(
      result.when(ok: (_) => null, err: (error) => error),
      same(noCareRecipientError),
    );
    expect(repo.calls, 0);
  });
}
