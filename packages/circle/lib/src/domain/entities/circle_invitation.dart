/// Une invitation au cercle familial d'une personne aidée (voir « Invitation au cercle » dans le glossaire).
/// Le jeton n'y figure jamais : la base n'en garde que l'empreinte, et ne la laisse pas lire.
class CircleInvitation {
  const CircleInvitation({
    required this.id,
    required this.careRecipientId,
    required this.email,
    required this.invitedBy,
    required this.createdAt,
    required this.expiresAt,
    this.acceptedAt,
    this.revokedAt,
  });

  final String id;
  final String careRecipientId;
  final String email;

  /// Le profil qui a créé l'invitation.
  final String invitedBy;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? acceptedAt;
  final DateTime? revokedAt;

  /// Ni acceptée, ni annulée, ni expirée à l'instant [now].
  bool isPendingAt(DateTime now) => acceptedAt == null && revokedAt == null && expiresAt.isAfter(now);
}

/// L'invitation qui vient d'être créée. Le [token] n'est rendu qu'à ce moment :
/// il sert à construire le lien d'invitation, la base ne peut plus le redonner.
class CreatedCircleInvitation {
  const CreatedCircleInvitation({required this.id, required this.token, required this.expiresAt});

  final String id;
  final String token;
  final DateTime expiresAt;
}
