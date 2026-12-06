/// API publique de la feature Messages du cercle (`vca_messages`).
/// Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart' show MessagesFeature, composeMessages;

export 'src/presentation/circle_messages_page.dart' show CircleMessagesPage;
export 'src/domain/entities/circle_message.dart'
    show CircleMessage, circleMessageAuthorName, circleMessageMaxLength;
export 'src/domain/repositories/circle_message_repository.dart' show CircleMessageRepository;
export 'src/domain/usecases/list_circle_messages.dart'
    show ListCircleMessages, makeListCircleMessages;
export 'src/domain/usecases/send_circle_message.dart' show SendCircleMessage, makeSendCircleMessage;
