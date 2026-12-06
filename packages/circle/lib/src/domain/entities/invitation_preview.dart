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

/// 32 octets en base64url sans `=` : la forme exacte des jetons créés par la base.
final _token = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// Vrai si [token] a la forme d'un jeton d'invitation. Un jeton mal formé n'est
/// jamais envoyé à la base : il ne peut correspondre à aucune invitation.
bool isWellFormedInvitationToken(String token) => _token.hasMatch(token);
