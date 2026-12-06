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
    this.isVisit = false,
  });

  final String id;
  final String careRecipientId;

  final String content;

  /// Humeur et repas notés par l'EHPAD. Null quand ils ne sont pas renseignés.
  final String? mood;
  final String? meal;

  /// Jour dont parle l'entrée, sans heure (`journal_entries.entry_date`).
  final DateTime entryDate;

  /// Moment de la publication. Départage deux entrées du même jour.
  final DateTime createdAt;

  /// Vrai pour une visite passée que l'app Aîné glisse parmi les nouvelles :
  /// ce n'est pas une publication de l'EHPAD, l'écran la titre « Visite du … »
  /// et n'affiche pas de date de publication.
  final bool isVisit;
}
