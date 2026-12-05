/// Une nouvelle publiée par l'EHPAD sur une personne aidée (voir « Journal EHPAD »).
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.careRecipientId,
    required this.content,
    required this.entryDate,
    required this.createdAt,
    this.mood,
    this.meal,
  });

  final String id;
  final String careRecipientId;
  final String content;

  /// Humeur notée par l'EHPAD. Null quand elle n'est pas renseignée.
  final String? mood;

  /// Repas noté par l'EHPAD. Null quand il n'est pas renseigné.
  final String? meal;

  /// Jour dont parle l'entrée, sans heure (`journal_entries.entry_date`).
  final DateTime entryDate;

  /// Moment de la publication. Départage deux entrées du même jour.
  final DateTime createdAt;
}
