/// Ce qu'un lien d'invitation permet, vu par la personne qui l'ouvre.
/// [joined] n'est rendu que par l'acceptation : la personne vient de rejoindre le cercle.
enum InvitationStatus { valid, expired, used, revoked, alreadyMember, unknown, joined }

/// L'aperçu d'une invitation avant de rejoindre le cercle. Les noms ne sont
/// remplis que si le lien est valable ou si la personne est déjà membre.
class InvitationPreview {
  const InvitationPreview({required this.status, this.careRecipientName, this.inviterName, this.expiresAt});

  final InvitationStatus status;
  final String? careRecipientName;
  final String? inviterName;
  final DateTime? expiresAt;
}

/// Le résultat de « Rejoindre le cercle ». [careRecipientId] est rempli quand la
/// personne a rejoint le cercle ou en faisait déjà partie.
class AcceptInvitationOutcome {
  const AcceptInvitationOutcome({required this.status, this.careRecipientId});

  final InvitationStatus status;
  final String? careRecipientId;
}
