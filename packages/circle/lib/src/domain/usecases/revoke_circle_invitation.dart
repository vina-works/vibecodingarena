import 'package:vca_shared/vca_shared.dart';

import '../repositories/circle_invitation_repository.dart';

typedef RevokeCircleInvitation = Future<Result<void>> Function({required String invitationId});

/// Annule une invitation au cercle : son lien ne permet plus de rejoindre le cercle.
RevokeCircleInvitation makeRevokeCircleInvitation({required CircleInvitationRepository repository}) =>
    ({required String invitationId}) => repository.revokeInvitation(invitationId: invitationId);
