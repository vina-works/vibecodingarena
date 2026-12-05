import 'package:vca_circle/src/domain/repositories/circle_invitation_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository des invitations, sans réseau.
class FakeCircleInvitationRepository implements CircleInvitationRepository {
  AppError? inviteError;
  AppError? acceptError;
  final invited = <(String careRecipientId, String email)>[];
  final accepted = <String>[];

  @override
  Future<Result<void>> inviteToCircle({required String careRecipientId, required String email}) async {
    invited.add((careRecipientId, email));
    return inviteError == null ? const Result.ok(null) : Result.err(inviteError!);
  }

  @override
  Future<Result<String>> acceptCircleInvitation(String token) async {
    accepted.add(token);
    return acceptError == null ? const Result.ok('proche-1') : Result.err(acceptError!);
  }
}
