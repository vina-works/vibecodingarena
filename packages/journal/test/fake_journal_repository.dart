import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/domain/repositories/journal_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakeJournalRepository implements JournalRepository {
  FakeJournalRepository(this.result);

  final Result<List<JournalEntry>> result;
  int calls = 0;
  String? lastCareRecipientId;

  @override
  Future<Result<List<JournalEntry>>> listJournalEntries({required String careRecipientId}) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    return result;
  }
}
