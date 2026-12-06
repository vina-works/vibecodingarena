import 'package:vca_shared/vca_shared.dart';

import '../entities/elder_journal.dart';
import '../repositories/elder_journal_repository.dart';
import 'list_journal_entries.dart';

const noLinkedCareRecipientAccountError = AppError(
  AppErrorCode.validation,
  "Votre compte n'est pas encore relié à votre fiche.",
);

typedef LoadElderJournal =
    Future<Result<ElderJournal>> Function({required String careRecipientId});

/// Charge les nouvelles publiées par l'EHPAD sur la personne aidée,
/// triées de la plus récente à la plus ancienne.
LoadElderJournal makeLoadElderJournal({
  required ElderJournalRepository repository,
}) => ({required String careRecipientId}) async {
  if (careRecipientId.trim().isEmpty) {
    return const Result.err(noLinkedCareRecipientAccountError);
  }
  final res = await repository.loadElderJournal(
    careRecipientId: careRecipientId.trim(),
  );
  return res.when(
    ok: (journal) => Result.ok(
      ElderJournal(
        organizationName: journal.organizationName,
        entries: sortNewestFirst(journal.entries),
      ),
    ),
    err: Result.err,
  );
};
