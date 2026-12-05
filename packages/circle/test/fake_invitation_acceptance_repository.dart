import 'package:vca_circle/src/domain/entities/invitation_preview.dart';
import 'package:vca_circle/src/domain/repositories/invitation_acceptance_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakeInvitationAcceptanceRepository implements InvitationAcceptanceRepository {
  InvitationPreview preview = const InvitationPreview(status: InvitationStatus.valid);
  AcceptInvitationOutcome outcome = const AcceptInvitationOutcome(status: InvitationStatus.joined);
  AppError? error;
  int calls = 0;
  String? lastToken;

  @override
  Future<Result<InvitationPreview>> previewInvitation({required String token}) async {
    calls++;
    lastToken = token;
    final e = error;
    return e == null ? Result.ok(preview) : Result.err(e);
  }

  @override
  Future<Result<AcceptInvitationOutcome>> acceptInvitation({required String token}) async {
    calls++;
    lastToken = token;
    final e = error;
    return e == null ? Result.ok(outcome) : Result.err(e);
  }
}
