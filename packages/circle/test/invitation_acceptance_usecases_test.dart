import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/invitation_preview.dart';
import 'package:vca_circle/src/domain/usecases/accept_circle_invitation.dart';
import 'package:vca_circle/src/domain/usecases/preview_circle_invitation.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_invitation_acceptance_repository.dart';

/// Un jeton comme la base en produit : 32 octets en base64url, sans `=`.
const _token = 'Ab9_-xYz0123456789abcdefghijklmnopqrstuvwxy';

final _malformed = ['', 'court', '${_token}A', '${_token.substring(1)}=', '${_token.substring(1)}/'];

void main() {
  group('previewCircleInvitation', () {
    test("rend l'aperçu de la base pour un jeton bien formé", () async {
      final preview = InvitationPreview(
          status: InvitationStatus.valid, careRecipientName: 'Mamie', inviterName: 'Léa', expiresAt: DateTime.utc(2026));
      final repo = FakeInvitationAcceptanceRepository()..preview = preview;
      final res = await makePreviewCircleInvitation(repository: repo)(token: _token);
      expect((res.when(ok: (p) => p, err: (e) => e), repo.lastToken), (preview, _token));
    });

    test('un jeton mal formé rend « inconnu » sans appeler la base', () async {
      final repo = FakeInvitationAcceptanceRepository();
      final preview = makePreviewCircleInvitation(repository: repo);
      for (final token in _malformed) {
        final res = await preview(token: token);
        expect(res.when(ok: (p) => (p.status, p.careRecipientName, p.inviterName), err: (e) => e),
            (InvitationStatus.unknown, null, null),
            reason: token);
      }
      expect(repo.calls, 0);
    });

    test("rend l'erreur de la base", () async {
      const error = AppError(AppErrorCode.unauthenticated, 'Reconnecte-toi.');
      final repo = FakeInvitationAcceptanceRepository()..error = error;
      final res = await makePreviewCircleInvitation(repository: repo)(token: _token);
      expect(res.when(ok: (_) => null, err: (e) => e), error);
    });
  });

  group('acceptCircleInvitation', () {
    test('rend le résultat de la base pour un jeton bien formé', () async {
      const outcome = AcceptInvitationOutcome(status: InvitationStatus.joined, careRecipientId: 'proche-1');
      final repo = FakeInvitationAcceptanceRepository()..outcome = outcome;
      final res = await makeAcceptCircleInvitation(repository: repo)(token: _token);
      expect((res.when(ok: (o) => o, err: (e) => e), repo.lastToken), (outcome, _token));
    });

    test('un jeton mal formé rend « inconnu » sans appeler la base', () async {
      final repo = FakeInvitationAcceptanceRepository();
      final accept = makeAcceptCircleInvitation(repository: repo);
      for (final token in _malformed) {
        final res = await accept(token: token);
        expect(res.when(ok: (o) => (o.status, o.careRecipientId), err: (e) => e), (InvitationStatus.unknown, null),
            reason: token);
      }
      expect(repo.calls, 0);
    });

    test("rend l'erreur de la base", () async {
      const error = AppError(AppErrorCode.unauthenticated, 'Reconnecte-toi.');
      final repo = FakeInvitationAcceptanceRepository()..error = error;
      final res = await makeAcceptCircleInvitation(repository: repo)(token: _token);
      expect(res.when(ok: (_) => null, err: (e) => e), error);
    });
  });
}
