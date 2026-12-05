import 'package:vca_shared/vca_shared.dart';

/// Contrat des invitations dans le cercle. Envoyer l'e-mail demande la clé
/// secrète : la data passe par une fonction serveur.
abstract interface class CircleInvitationRepository {
  /// Invite [email] (déjà validée) dans le cercle de la personne aidée et envoie l'e-mail.
  Future<Result<void>> inviteToCircle({required String careRecipientId, required String email});

  /// Échange le jeton du lien contre une place dans le cercle ; rend la personne aidée.
  Future<Result<String>> acceptCircleInvitation(String token);
}
