import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_message.dart';

abstract interface class ChatRepository {
  /// Les messages du fil, du plus ancien au plus récent.
  Future<Result<List<CircleMessage>>> listMessages({required String careRecipientId});

  /// Écrit un message au nom de l'utilisateur connecté.
  Future<Result<CircleMessage>> sendMessage({
    required String careRecipientId,
    required String body,
  });
}
