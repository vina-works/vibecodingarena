import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_invitation.dart';
import '../repositories/circle_invitation_repository.dart';

typedef CreateCircleInvitation =
    Future<Result<CreatedCircleInvitation>> Function({required String careRecipientId, required String email});

/// Une partie locale, une arobase, un domaine avec un point, sans espace. La base refait le contrôle.
final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// La longueur maximale d'une adresse, la même que la contrainte de `circle_invitations.email`.
const _maxLength = 254;

const _invalidEmail = AppError(AppErrorCode.validation, "Cette adresse e-mail n'est pas valide.");

/// Invite une adresse e-mail dans le cercle d'une personne aidée. L'adresse est
/// rangée sans espaces autour et en minuscules, comme la base la garde ; une adresse
/// mal formée est refusée ici, sans rien demander à la base.
CreateCircleInvitation makeCreateCircleInvitation({required CircleInvitationRepository repository}) =>
    ({required String careRecipientId, required String email}) async {
      final clean = email.trim().toLowerCase();
      if (clean.length > _maxLength || !_email.hasMatch(clean)) return const Result.err(_invalidEmail);
      return repository.createInvitation(careRecipientId: careRecipientId, email: clean);
    };
