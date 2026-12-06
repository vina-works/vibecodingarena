import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_invitation.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class CircleInvitationRepository {
  /// Crée une invitation au cercle de [careRecipientId] pour [email], déjà validée
  /// par le use case. Une invitation en attente pour la même adresse est annulée.
  Future<Result<CreatedCircleInvitation>> createInvitation({required String careRecipientId, required String email});

  /// Les invitations du cercle de [careRecipientId] ni acceptées ni annulées, dans
  /// n'importe quel ordre. L'expiration se vérifie dans le use case.
  Future<Result<List<CircleInvitation>>> listOpenInvitations({required String careRecipientId});

  /// Annule l'invitation [invitationId]. L'annuler deux fois ne fait rien.
  Future<Result<void>> revokeInvitation({required String invitationId});
}
