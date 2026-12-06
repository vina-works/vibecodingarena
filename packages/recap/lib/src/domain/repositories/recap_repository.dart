import 'package:vca_shared/vca_shared.dart';

import '../entities/monthly_recap.dart';

/// Contrat d'accès aux Carnets du mois.
abstract interface class RecapRepository {
  /// Liste les résidents rattachés à un EHPAD donné.
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  });

  /// Liste les Carnets du mois d'une personne aidée, du plus récent au plus ancien.
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  });

  /// Crée une URL signée temporaire pour ouvrir ou télécharger un PDF.
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  });

  /// Déclenche la génération serveur du Carnet du mois pour une période `AAAA-MM`.
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  });
}
