import 'package:vca_shared/vca_shared.dart';

import '../repositories/circle_invitation_repository.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

const invalidInviteeEmailError = AppError(AppErrorCode.validation, "Écris l'adresse e-mail du proche à inviter.");

typedef InviteToCircle = Future<Result<void>> Function({required String careRecipientId, required String email});

/// Invite un proche dans le cercle par e-mail. Une adresse invalide est refusée
/// ici, sans rien envoyer.
InviteToCircle makeInviteToCircle({required CircleInvitationRepository repository}) =>
    ({required careRecipientId, required email}) async {
      final address = email.trim();
      if (!_emailPattern.hasMatch(address)) return const Result.err(invalidInviteeEmailError);
      return repository.inviteToCircle(careRecipientId: careRecipientId, email: address);
    };
