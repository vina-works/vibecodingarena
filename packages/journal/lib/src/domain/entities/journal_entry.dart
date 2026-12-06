/// Une nouvelle publiée par l'EHPAD sur une personne aidée (voir « Journal EHPAD »).
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.careRecipientId,
    required this.content,
    required this.entryDate,
    required this.createdAt,
    this.title,
    this.mood,
    this.meal,
  });

  final String id;
  final String careRecipientId;

  /// Titre court publié par l'EHPAD, null pour une nouvelle d'avant la colonne.
  final String? title;

  final String content;

  /// Humeur et repas notés par l'EHPAD. Null quand ils ne sont pas renseignés.
  final String? mood;
  final String? meal;

  /// Jour dont parle l'entrée, sans heure (`journal_entries.entry_date`).
  final DateTime entryDate;

  /// Moment de la publication. Départage deux entrées du même jour.
  final DateTime createdAt;
}
