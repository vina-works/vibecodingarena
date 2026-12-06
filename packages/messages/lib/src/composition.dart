import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_circle_message_repository.dart';
import 'domain/usecases/list_circle_messages.dart';
import 'domain/usecases/send_circle_message.dart';
import 'presentation/circle_messages_page.dart';

/// Les use cases des Messages du cercle, prêts à brancher dans une app.
class MessagesFeature {
  const MessagesFeature({required this.listMessages, required this.sendMessage});

  final ListCircleMessages listMessages;
  final SendCircleMessage sendMessage;

  /// Le fil du cercle d'une personne aidée, prêt à poser dans un onglet.
  Widget page({required String careRecipientId}) => CircleMessagesPage(
    careRecipientId: careRecipientId,
    listMessages: listMessages,
    sendMessage: sendMessage,
  );
}

/// Câblage Supabase de la feature `vca_messages`.
MessagesFeature composeMessages(SupabaseClient client) {
  final repository = SupabaseCircleMessageRepository(client);
  return MessagesFeature(
    listMessages: makeListCircleMessages(repository: repository),
    sendMessage: makeSendCircleMessage(repository: repository),
  );
}
