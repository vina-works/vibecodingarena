import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_message.dart';

/// Contrat d'accès aux Messages du cercle.
abstract interface class CircleMessageRepository {
  /// Les messages du fil d'une personne aidée, du plus récent au plus ancien.
  Future<Result<List<CircleMessage>>> listMessages({required String careRecipientId});

  /// Écrit un message au cercle d'une personne aidée, au nom du compte connecté.
  /// [caregiversOnly] en fait un Message entre aidants, que le compte Aîné ne lit pas.
  Future<Result<void>> sendMessage({
    required String careRecipientId,
    required String body,
    bool caregiversOnly = false,
  });
}
