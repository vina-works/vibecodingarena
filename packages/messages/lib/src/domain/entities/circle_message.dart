/// Longueur maximale d'un message, la même que la contrainte de la base.
const circleMessageMaxLength = 2000;

/// Un Message du cercle : un texte écrit au fil d'une personne aidée par un
/// membre de son cercle ou par son compte Aîné lié, lu par tout ce cercle et
/// par le compte Aîné, sauf un Message entre aidants.
class CircleMessage {
  const CircleMessage({
    required this.id,
    required this.careRecipientId,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.createdAt,
    required this.isMine,
    this.authorPhotoPath,
    this.caregiversOnly = false,
  });

  final String id;
  final String careRecipientId;
  final String authorId;

  /// Le nom affiché de l'auteur, jamais vide (voir [circleMessageAuthorName]).
  final String authorName;

  /// Le chemin de sa photo dans le bucket `profile-photos`, s'il en a une.
  final String? authorPhotoPath;
  final String body;
  final DateTime createdAt;

  /// Vrai quand le compte connecté a écrit ce message.
  final bool isMine;

  /// Vrai pour un Message entre aidants : seul le cercle le lit, jamais le
  /// compte Aîné (la base le lui cache).
  final bool caregiversOnly;
}

/// Le nom qui signe un message : le pseudo, sinon le prénom du nom complet.
/// Jamais l'adresse e-mail, et jamais le nom de l'app : « Un proche » en dernier recours.
String circleMessageAuthorName({required String? displayName, required String? fullName}) {
  final pseudo = displayName?.trim() ?? '';
  if (pseudo.isNotEmpty) return pseudo;
  final firstName = (fullName ?? '').trim().split(RegExp(r'\s+')).first;
  if (firstName.isNotEmpty) return firstName;
  return 'Un proche';
}
