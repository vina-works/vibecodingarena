import 'package:vca_shared/vca_shared.dart';

import '../entities/pending_visit.dart';

/// Contrat que la couche data doit implémenter pour proposer une visite
/// (voir « Visite » dans le glossaire).
abstract interface class VisitRepository {
  /// Crée la visite et son inscription `proposee` pour la personne aidée.
  /// [location] est null quand la visite n'a pas de lieu.
  Future<Result<void>> proposeVisit({
    required String careRecipientId,
    required DateTime startsAt,
    required DateTime endsAt,
    required String message,
    required String? location,
  });

  /// Les visites proposées par l'utilisateur connecté à cette personne, sans
  /// réponse, non annulées et pas encore finies.
  Future<Result<List<PendingVisit>>> listMyPendingVisits({
    required String careRecipientId,
  });

  /// Retire la visite (`withdraw_visit`) : seul son auteur le peut, avant la
  /// réponse de la personne aidée.
  Future<Result<void>> withdrawVisit({required String activityId});
}
