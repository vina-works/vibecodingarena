import 'package:vca_shared/vca_shared.dart';

import '../entities/agenda_entry.dart';
import '../repositories/agenda_repository.dart';

typedef ListRecentVisits =
    Future<Result<List<AgendaEntry>>> Function({
      required String careRecipientId,
    });

const _unlinked = Result<List<AgendaEntry>>.err(
  AppError(
    AppErrorCode.validation,
    "Votre compte n'est pas encore relié à votre fiche.",
  ),
);

/// Combien de jours en arrière on garde une visite finie dans « Les nouvelles ».
const recentVisitsDays = 30;

/// Les visites acceptées déjà finies sur les trente derniers jours, la plus
/// récente d'abord. Une visite commencée mais pas finie reste dans « Prochaines
/// visites » : elle ne figure donc pas ici.
ListRecentVisits makeListRecentVisits({
  required AgendaRepository repository,
  DateTime Function() now = DateTime.now,
}) => ({required String careRecipientId}) async {
  final id = careRecipientId.trim();
  if (id.isEmpty) return _unlinked;
  final current = now();
  // Jours civils : un changement d'heure ne décale pas la borne d'une heure.
  final since = DateTime(
    current.year,
    current.month,
    current.day - recentVisitsDays,
  );
  final result = await repository.acceptedEntries(
    careRecipientId: id,
    endsAfter: since,
    startsBefore: current,
  );
  return result.when(
    ok: (entries) => Result.ok(
      entries.where((e) => e.isVisit && !e.endsAt.isAfter(current)).toList()
        ..sort((a, b) => b.endsAt.compareTo(a.endsAt)),
    ),
    err: (error) => Result<List<AgendaEntry>>.err(error),
  );
};
