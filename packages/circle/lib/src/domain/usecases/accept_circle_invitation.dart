import 'package:vca_shared/vca_shared.dart';

import '../entities/invitation_link.dart';
import '../entities/invitation_preview.dart';
import '../repositories/invitation_acceptance_repository.dart';

typedef AcceptCircleInvitation = Future<Result<AcceptInvitationOutcome>> Function({required String token});

/// Rejoindre le cercle par une invitation. Un jeton mal formé rend « inconnu »
/// sans rien demander à la base.
AcceptCircleInvitation makeAcceptCircleInvitation({required InvitationAcceptanceRepository repository}) =>
    ({required String token}) async => isInvitationToken(token)
    ? repository.acceptInvitation(token: token)
    : const Result.ok(AcceptInvitationOutcome(status: InvitationStatus.unknown));
