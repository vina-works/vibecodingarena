import 'package:vca_shared/vca_shared.dart';

import '../entities/elder_journal.dart';

/// Lecture seule : le compte Aîné ne publie, ne modifie et ne supprime rien.
abstract interface class ElderJournalRepository {
  Future<Result<ElderJournal>> loadElderJournal({
    required String careRecipientId,
  });
}
