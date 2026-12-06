import 'package:vca_shared/vca_shared.dart';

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
}
