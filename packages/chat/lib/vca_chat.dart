/// API publique de la feature chat (le fil du cercle). Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart' show ChatFeature, ChatUseCases;
export 'src/domain/entities/circle_message.dart';
export 'src/domain/repositories/chat_repository.dart';
export 'src/domain/usecases/list_messages.dart' show ListMessages;
export 'src/domain/usecases/send_message.dart' show SendMessage, maxMessageLength;
export 'src/presentation/chat_controller.dart';
export 'src/presentation/chat_page.dart';
