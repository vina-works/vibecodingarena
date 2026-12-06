import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_message.dart';
import '../repositories/chat_repository.dart';

/// Même borne que la contrainte de `circle_messages.body` en base.
const maxMessageLength = 2000;

typedef SendMessage = Future<Result<CircleMessage>> Function({
  required String careRecipientId,
  required String body,
});

SendMessage makeSendMessage({required ChatRepository repository}) {
  return ({required careRecipientId, required body}) {
    final text = body.trim();
    if (text.isEmpty) {
      return Future.value(const Result.err(
        AppError(AppErrorCode.validation, 'Écris un message avant de l\'envoyer.'),
      ));
    }
    if (text.length > maxMessageLength) {
      return Future.value(const Result.err(
        AppError(
          AppErrorCode.validation,
          'Ton message est trop long : $maxMessageLength caractères au plus.',
        ),
      ));
    }
    return repository.sendMessage(careRecipientId: careRecipientId, body: text);
  };
}
