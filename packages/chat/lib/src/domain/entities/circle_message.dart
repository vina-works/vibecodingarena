/// Un message du fil du cercle familial d'une personne aidée.
class CircleMessage {
  const CircleMessage({
    required this.id,
    required this.careRecipientId,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String careRecipientId;
  final String authorId;

  /// Le nom lu dans le profil de l'auteur ; vide quand il n'en a pas.
  final String authorName;
  final String body;
  final DateTime createdAt;
}
