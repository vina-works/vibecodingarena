import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_message.dart';
import '../repositories/chat_repository.dart';

typedef ListMessages = Future<Result<List<CircleMessage>>> Function({
  required String careRecipientId,
});

ListMessages makeListMessages({required ChatRepository repository}) {
  return ({required careRecipientId}) =>
      repository.listMessages(careRecipientId: careRecipientId);
}
