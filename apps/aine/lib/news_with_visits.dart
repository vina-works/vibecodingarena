import 'package:vca_activities/vca_activities.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_shared/vca_shared.dart';

/// « Les nouvelles » de l'app Aîné : les nouvelles de l'EHPAD, avec les visites
/// déjà passées glissées parmi elles (#36). Seule l'app connaît les deux
/// features : le journal ne sait rien des visites.
///
/// Si les visites ne se chargent pas, les nouvelles s'affichent seules : une
/// panne de l'agenda ne doit pas cacher ce que l'EHPAD a écrit. Si les
/// nouvelles échouent, l'erreur reste celle de l'écran.
LoadElderJournal makeLoadNewsWithVisits({
  required LoadElderJournal loadJournal,
  required ListRecentVisits listRecentVisits,
}) => ({required String careRecipientId}) async {
  // Les deux lectures partent ensemble : l'écran n'attend pas leurs latences
  // l'une après l'autre.
  final (journal, visits) = await (
    loadJournal(careRecipientId: careRecipientId),
    listRecentVisits(careRecipientId: careRecipientId),
  ).wait;
  return journal.when(
    ok: (value) => visits.when(
      ok: (list) => Result.ok(_merge(value, list, careRecipientId)),
      err: (_) => Result.ok(value),
    ),
    err: Result.err,
  );
};

ElderJournal _merge(
  ElderJournal journal,
  List<AgendaEntry> visits,
  String careRecipientId,
) {
  final merged = [
    ...journal.entries,
    for (final visit in visits) _asEntry(visit, careRecipientId),
  ];
  // Tri stable, le plus récent d'abord : le jour, puis l'heure de publication
  // (pour une visite, l'heure où elle a fini).
  final indexed = [for (var i = 0; i < merged.length; i++) (i, merged[i])];
  indexed.sort((a, b) {
    final byDate = b.$2.entryDate.compareTo(a.$2.entryDate);
    if (byDate != 0) return byDate;
    final byCreation = b.$2.createdAt.compareTo(a.$2.createdAt);
    return byCreation != 0 ? byCreation : a.$1.compareTo(b.$1);
  });
  return ElderJournal(
    organizationName: journal.organizationName,
    entries: [for (final (_, entry) in indexed) entry],
  );
}

JournalEntry _asEntry(AgendaEntry visit, String careRecipientId) {
  final place = visit.location?.trim();
  final where = place == null || place.isEmpty ? '' : ', $place';
  return JournalEntry(
    id: 'visite-${visit.registrationId}',
    careRecipientId: careRecipientId,
    content:
        '${visit.title}, de ${_hour(visit.startsAt)} à ${_hour(visit.endsAt)}'
        '$where.',
    entryDate: DateTime(
      visit.startsAt.year,
      visit.startsAt.month,
      visit.startsAt.day,
    ),
    createdAt: visit.endsAt,
    isVisit: true,
  );
}

/// « 15 h », « 9 h 05 ».
String _hour(DateTime at) => at.minute == 0
    ? '${at.hour} h'
    : '${at.hour} h ${at.minute.toString().padLeft(2, '0')}';
