import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_message.dart';
import '../repositories/circle_message_repository.dart';

/// Lit le fil du cercle d'une personne aidée, du plus ancien au plus récent.
typedef ListCircleMessages =
    Future<Result<List<CircleMessage>>> Function({required String careRecipientId});

ListCircleMessages makeListCircleMessages({required CircleMessageRepository repository}) {
  return ({required String careRecipientId}) async {
    final id = careRecipientId.trim();
    if (id.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Choisis un proche pour lire les messages de son cercle.',
        ),
      );
    }
    final result = await repository.listMessages(careRecipientId: id);
    // Le repository rend le plus récent d'abord ; un fil se lit de haut en bas.
    return result.when(ok: (messages) => Result.ok(messages.reversed.toList()), err: Result.err);
  };
}
