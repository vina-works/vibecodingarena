import 'package:vca_shared/vca_shared.dart';

import '../entities/invitation_link.dart';
import '../entities/invitation_preview.dart';
import '../repositories/invitation_acceptance_repository.dart';

typedef PreviewCircleInvitation = Future<Result<InvitationPreview>> Function({required String token});

/// L'aperçu d'une invitation au cercle, avant de la rejoindre. Un jeton mal formé
/// rend « inconnu » sans rien demander à la base.
PreviewCircleInvitation makePreviewCircleInvitation({required InvitationAcceptanceRepository repository}) =>
    ({required String token}) async => isInvitationToken(token)
    ? repository.previewInvitation(token: token)
    : const Result.ok(InvitationPreview(status: InvitationStatus.unknown));
