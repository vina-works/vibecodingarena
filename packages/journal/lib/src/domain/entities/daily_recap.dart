import 'journal_entry.dart';

/// Le récap d'une journée pour une personne aidée : les nouvelles du journal
/// publiées ce jour-là, la plus récente en premier. Le journal n'existe que
/// pour les résidents d'EHPAD : une personne aidée hors EHPAD a un récap vide.
class DailyRecap {
  const DailyRecap({
    required this.careRecipientId,
    required this.day,
    required this.entries,
  });

  final String careRecipientId;

  /// Le jour local, sans heure.
  final DateTime day;

  final List<JournalEntry> entries;

  bool get isEmpty => entries.isEmpty;
}
