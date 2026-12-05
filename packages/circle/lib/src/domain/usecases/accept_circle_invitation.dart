import 'package:vca_shared/vca_shared.dart';

import '../repositories/circle_invitation_repository.dart';

typedef AcceptCircleInvitation = Future<Result<String>> Function(String token);

/// Accepte l'invitation du lien reçu par e-mail ; rend la personne aidée du cercle rejoint.
AcceptCircleInvitation makeAcceptCircleInvitation({required CircleInvitationRepository repository}) =>
    (token) async {
      final clean = token.trim();
      if (clean.isEmpty) {
        return const Result.err(AppError(AppErrorCode.validation, "Ce lien d'invitation est incomplet."));
      }
      return repository.acceptCircleInvitation(clean);
    };
