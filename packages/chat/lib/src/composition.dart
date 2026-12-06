import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_chat_repository.dart';
import 'domain/repositories/chat_repository.dart';
import 'domain/usecases/list_messages.dart';
import 'domain/usecases/send_message.dart';
import 'presentation/chat_page.dart';

/// Les use cases du fil, câblés sur un repository.
class ChatUseCases {
  const ChatUseCases({required this.listMessages, required this.sendMessage});

  final ListMessages listMessages;
  final SendMessage sendMessage;

  factory ChatUseCases.fromRepository(ChatRepository repository) => ChatUseCases(
        listMessages: makeListMessages(repository: repository),
        sendMessage: makeSendMessage(repository: repository),
      );
}

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
class ChatFeature {
  ChatFeature(this.client);

  final SupabaseClient client;

  late final ChatUseCases _useCases =
      ChatUseCases.fromRepository(SupabaseChatRepository(client));

  Widget page({required String careRecipientId}) => ChatPage(
        careRecipientId: careRecipientId,
        currentUserId: client.auth.currentUser?.id,
        useCases: _useCases,
      );
}
