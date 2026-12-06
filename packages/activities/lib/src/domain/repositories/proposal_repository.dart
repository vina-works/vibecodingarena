import 'package:vca_shared/vca_shared.dart';

import '../entities/activity_proposal.dart';

/// Contrat de l'écran de proposition de l'app Aîné (AIN-04, #34).
abstract interface class ProposalRepository {
  /// La proposition en attente de cette personne aidée, celle dont l'activité
  /// commence le plus tôt. Null s'il n'y en a aucune.
  Future<Result<ActivityProposal?>> pendingProposal({
    required String careRecipientId,
  });

  /// Enregistre la réponse à une proposition encore en attente. Si elle a déjà
  /// reçu une réponse (autre appareil, double envoi), rend son état courant
  /// sans rien réécrire.
  Future<Result<ActivityProposal>> answerProposal({
    required String registrationId,
    required bool accepted,
  });
}
