import 'package:vca_journal/src/domain/entities/ehpad_resident.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/repositories/journal_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakeJournalRepository implements JournalRepository {
  FakeJournalRepository(
    this.result, {
    List<EhpadResident>? residents,
  }) : residents = residents ?? [];

  final Result<List<JournalEntry>> result;
  final List<EhpadResident> residents;
  final List<JournalEntry> createdEntries = [];
  int calls = 0;
  String? lastCareRecipientId;

  @override
  Future<Result<List<JournalEntry>>> listJournalEntries({
    required String careRecipientId,
  }) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    return result.when(
      ok: (entries) => Result.ok([
        ...createdEntries.where((e) => e.careRecipientId == careRecipientId),
        ...entries,
      ]),
      err: Result.err,
    );
  }

  @override
  Future<Result<List<EhpadResident>>> listEhpadResidents({
    required String ehpadId,
  }) async =>
      Result.ok(List.of(residents));

  @override
  Future<Result<JournalEntry>> createJournalEntry({
    required String ehpadId,
    required String careRecipientId,
    required String content,
    String? title,
    String? mood,
    String? meal,
    required DateTime entryDate,
  }) async {
    final entry = JournalEntry(
      id: 'entry-${createdEntries.length + 1}',
      careRecipientId: careRecipientId,
      title: title,
      content: content,
      mood: mood,
      meal: meal,
      entryDate: entryDate,
      createdAt: DateTime.utc(2026, 12, 5, 12),
    );
    createdEntries.insert(0, entry);
    return Result.ok(entry);
  }
}
