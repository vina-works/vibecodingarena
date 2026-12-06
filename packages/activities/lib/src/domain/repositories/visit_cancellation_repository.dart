import 'package:vca_shared/vca_shared.dart';

/// Contrat de l'annulation d'une visite par la personne aidée (AIN-06, #36).
abstract interface class VisitCancellationRepository {
  /// Annule une visite que la personne aidée avait acceptée. La base garde qui
  /// a annulé et quand, et ne supprime rien. Annuler deux fois ne change rien.
  Future<Result<void>> cancelVisit({required String registrationId});
}
