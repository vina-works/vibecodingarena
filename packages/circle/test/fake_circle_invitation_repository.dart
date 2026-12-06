import 'package:vca_circle/src/domain/entities/circle_invitation.dart';
import 'package:vca_circle/src/domain/repositories/circle_invitation_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakeCircleInvitationRepository implements CircleInvitationRepository {
  final List<CircleInvitation> invitations = [];
  AppError? error;
  int createCalls = 0;
  int listCalls = 0;
  String? lastEmail;
  String? lastListedCareRecipientId;
  String? lastRevokedId;

  @override
  Future<Result<CreatedCircleInvitation>> createInvitation(
      {required String careRecipientId, required String email}) async {
    createCalls++;
    lastEmail = email;
    final e = error;
    if (e != null) return Result.err(e);
    return Result.ok(CreatedCircleInvitation(id: 'inv-$createCalls', token: 'jeton', expiresAt: DateTime.utc(2026, 12, 13, 12)));
  }

  @override
  Future<Result<List<CircleInvitation>>> listOpenInvitations({required String careRecipientId}) async {
    listCalls++;
    lastListedCareRecipientId = careRecipientId;
    final e = error;
    return e == null ? Result.ok([...invitations]) : Result.err(e);
  }

  @override
  Future<Result<void>> revokeInvitation({required String invitationId}) async {
    lastRevokedId = invitationId;
    final e = error;
    return e == null ? const Result.ok(null) : Result.err(e);
  }
}
