import 'package:vca_shared/vca_shared.dart';

import '../entities/invitation_preview.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class InvitationAcceptanceRepository {
  /// L'aperçu de l'invitation de [token], déjà vérifié par le use case. Ne consomme rien.
  Future<Result<InvitationPreview>> previewInvitation({required String token});

  /// Fait rejoindre le cercle de l'invitation de [token] au compte connecté.
  Future<Result<AcceptInvitationOutcome>> acceptInvitation({required String token});
}
