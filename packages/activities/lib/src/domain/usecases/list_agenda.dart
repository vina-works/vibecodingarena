import 'package:vca_shared/vca_shared.dart';

import '../entities/agenda_entry.dart';
import '../repositories/agenda_repository.dart';

typedef ListUpcomingAgenda =
    Future<Result<List<AgendaEntry>>> Function({
      required String careRecipientId,
    });

typedef ListTodayAgenda =
    Future<Result<List<AgendaEntry>>> Function({
      required String careRecipientId,
    });

const _unlinked = Result<List<AgendaEntry>>.err(
  AppError(
    AppErrorCode.validation,
    "Votre compte n'est pas encore relié à votre fiche.",
  ),
);

/// Ce qui reste à venir : les rendez-vous acceptés qui ne sont pas finis.
ListUpcomingAgenda makeListUpcomingAgenda({
  required AgendaRepository repository,
  DateTime Function() now = DateTime.now,
}) => ({required String careRecipientId}) async {
  final id = careRecipientId.trim();
  if (id.isEmpty) return _unlinked;
  return repository.acceptedEntries(careRecipientId: id, endsAfter: now());
};

/// Ce qui commence aujourd'hui (jour de l'appareil), y compris ce qui est déjà
/// passé : le récap de la journée dit toute la journée.
ListTodayAgenda makeListTodayAgenda({
  required AgendaRepository repository,
  DateTime Function() now = DateTime.now,
}) => ({required String careRecipientId}) async {
  final id = careRecipientId.trim();
  if (id.isEmpty) return _unlinked;
  final current = now();
  // Jours civils : le jour d'un changement d'heure ne fait pas 24 heures.
  final dayStart = DateTime(current.year, current.month, current.day);
  final nextDay = DateTime(current.year, current.month, current.day + 1);
  final result = await repository.acceptedEntries(
    careRecipientId: id,
    endsAfter: dayStart,
    startsBefore: nextDay,
  );
  return result.when(
    ok: (entries) => Result.ok(
      entries.where((e) => !e.startsAt.isBefore(dayStart)).toList(),
    ),
    err: (error) => Result<List<AgendaEntry>>.err(error),
  );
};
