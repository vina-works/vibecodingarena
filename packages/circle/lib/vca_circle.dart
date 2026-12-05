/// API publique de la feature circle. Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart' show CircleFeature, composeGetLinkedCareRecipient;
export 'src/domain/entities/care_recipient.dart';
export 'src/domain/usecases/get_linked_care_recipient.dart' show GetLinkedCareRecipient;
