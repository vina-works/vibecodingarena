/// Rôle d'un membre dans le cercle familial. Les noms suivent les valeurs de la colonne `circle_members.role`.
enum CircleMemberRole {
  principal,
  membre;

  /// Retourne `null` pour une valeur inconnue, pour que la data décide quoi en faire.
  static CircleMemberRole? fromName(String? name) => values.asNameMap()[name];
}

/// Un proche qui fait partie du cercle familial d'une personne aidée (voir « Cercle familial » dans le glossaire).
class CircleMember {
  const CircleMember({
    required this.id,
    required this.profileId,
    required this.role,
    required this.joinedAt,
    this.fullName,
    this.displayName,
    this.phoneSharedWithElder = false,
  });

  final String id;
  final String profileId;
  final CircleMemberRole role;

  /// Choix du membre lui-même, pour ce cercle, décoché par défaut.
  final bool phoneSharedWithElder;

  /// Le moment où la personne a rejoint le cercle. Null pour une ligne en attente,
  /// l'ancienne façon d'inviter (voir D-05 dans le glossaire).
  final DateTime? joinedAt;

  /// Le nom complet du profil. Null quand la base ne le laisse pas lire ou qu'il n'est pas renseigné.
  final String? fullName;

  /// Le pseudo du profil, même règle que [fullName].
  final String? displayName;

  /// Le nom à montrer : le pseudo, choix produit de Terence (le nom complet n'est rempli par aucun écran).
  String? get name => displayName;

  /// Invité mais pas encore entré dans le cercle : l'écran le montre « Invité ».
  bool get isPending => joinedAt == null;
}
