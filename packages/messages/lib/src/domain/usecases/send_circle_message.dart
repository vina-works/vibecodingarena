import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_message.dart';
import '../repositories/circle_message_repository.dart';

/// Écrit un message au cercle d'une personne aidée.
typedef SendCircleMessage =
    Future<Result<void>> Function({required String careRecipientId, required String body});

SendCircleMessage makeSendCircleMessage({required CircleMessageRepository repository}) {
  return ({required String careRecipientId, required String body}) async {
    final id = careRecipientId.trim();
    if (id.isEmpty) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Choisis un proche pour écrire à son cercle.'),
      );
    }
    final text = body.trim();
    if (text.isEmpty) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Écris ton message avant de l\'envoyer.'),
      );
    }
    if (text.length > circleMessageMaxLength) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Ton message dépasse $circleMessageMaxLength caractères. Raccourcis-le.',
        ),
      );
    }
    return repository.sendMessage(careRecipientId: id, body: text);
  };
}
