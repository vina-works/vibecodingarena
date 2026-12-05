import 'package:vca_shared/vca_shared.dart';

import '../entities/journal_entry.dart';
import '../repositories/journal_repository.dart';

/// Erreur quand aucune personne aidée n'est choisie.
const noCareRecipientError = AppError(
  AppErrorCode.validation,
  "Choisis d'abord un proche dans l'onglet Cercle.",
);

typedef ListJournalEntries = Future<Result<List<JournalEntry>>> Function({
  required String careRecipientId,
});

/// Le journal EHPAD d'une personne aidée, la plus récente en haut.
///
/// Le tri est refait ici pour que l'ordre du journal ne dépende pas de la data.
ListJournalEntries makeListJournalEntries({required JournalRepository repository}) =>
    ({required String careRecipientId}) async {
      if (careRecipientId.trim().isEmpty) {
        return const Result.err(noCareRecipientError);
      }
      final res = await repository.listJournalEntries(careRecipientId: careRecipientId);
      return res.when(
        ok: (entries) => Result.ok(sortNewestFirst(entries)),
        err: Result.err,
      );
    };

/// Tri stable : le jour le plus récent d'abord, puis la publication la plus récente.
List<JournalEntry> sortNewestFirst(List<JournalEntry> entries) {
  final indexed = [for (var i = 0; i < entries.length; i++) (i, entries[i])];
  indexed.sort((a, b) {
    final byDate = b.$2.entryDate.compareTo(a.$2.entryDate);
    if (byDate != 0) return byDate;
    final byCreation = b.$2.createdAt.compareTo(a.$2.createdAt);
    return byCreation != 0 ? byCreation : a.$1.compareTo(b.$1);
  });
  return [for (final (_, entry) in indexed) entry];
}
