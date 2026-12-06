/// API publique de la feature circle. Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart'
    show AcceptInvitationPageBuilder, CircleFeature, composeAcceptCircleInvitation, composeGetLinkedCareRecipient;
export 'src/domain/entities/care_recipient.dart';
export 'src/domain/entities/circle_invitation.dart';
export 'src/domain/entities/invitation_link.dart' show invitationLink, invitationTokenFrom;
export 'src/domain/usecases/get_linked_care_recipient.dart' show GetLinkedCareRecipient;
export 'src/domain/usecases/is_principal.dart' show IsPrincipal;
