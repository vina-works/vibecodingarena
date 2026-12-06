import 'package:vca_shared/vca_shared.dart';

import '../entities/upcoming_visit.dart';

/// Contrat de la carte « Prochaines visites » de l'app Aîné (AIN-06, #36).
abstract interface class UpcomingVisitsRepository {
  /// Les visites acceptées de cette personne aidée qui ne sont pas finies ni
  /// annulées, les plus proches d'abord.
  Future<Result<List<UpcomingVisit>>> upcomingVisits({
    required String careRecipientId,
  });
}
