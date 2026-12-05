import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_circle/src/data/repositories/supabase_circle_invitation_repository.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  test('lit une ligne de circle_invitations', () {
    final i = circleInvitationFromRow({
      'id': 'inv-1',
      'care_recipient_id': 'proche-1',
      'email': 'lea@exemple.fr',
      'invited_by': 'p1',
      'created_at': '2026-12-06T10:00:00+00:00',
      'expires_at': '2026-12-13T10:00:00+00:00',
      'accepted_at': null,
      'revoked_at': '2026-12-07T08:30:00+00:00',
    });
    expect(
      (i.id, i.careRecipientId, i.email, i.invitedBy, i.createdAt, i.expiresAt, i.acceptedAt, i.revokedAt),
      ('inv-1', 'proche-1', 'lea@exemple.fr', 'p1', DateTime.utc(2026, 12, 6, 10), DateTime.utc(2026, 12, 13, 10),
          null, DateTime.utc(2026, 12, 7, 8, 30)),
    );
  });

  test('lit la ligne rendue par create_circle_invitation', () {
    final c = createdCircleInvitationFromRow(
        {'id': 'inv-1', 'token': 'jeton', 'expires_at': '2026-12-13T10:00:00.123456+00:00'});
    expect((c.id, c.token, c.expiresAt), ('inv-1', 'jeton', DateTime.utc(2026, 12, 13, 10, 0, 0, 123, 456)));
  });

  test('traduit les codes Postgres du contrat', () {
    const fallback = AppError(AppErrorCode.unexpected, 'Raté.');
    AppError of(String? code) => invitationErrorFromCode(code, fallback);
    expect(
      [for (final code in ['42501', '54000', '22023', 'P0002', '55000']) of(code).code],
      [AppErrorCode.forbidden, AppErrorCode.conflict, AppErrorCode.validation, AppErrorCode.notFound,
        AppErrorCode.conflict],
    );
    expect(of('54000').message, "Trop d'invitations en attente. Réessaie plus tard.");
    expect([of('23505'), of(null)], [fallback, fallback]);
  });

  test("sans session, rien n'appelle la base", () async {
    final client = SupabaseClient('https://example.test', 'cle-publishable-de-test');
    addTearDown(client.dispose);
    final repo = SupabaseCircleInvitationRepository(client);
    AppErrorCode? code(Result<Object?> r) => r.when(ok: (_) => null, err: (e) => e.code);
    expect([
      code(await repo.createInvitation(careRecipientId: 'proche-1', email: 'lea@exemple.fr')),
      code(await repo.listOpenInvitations(careRecipientId: 'proche-1')),
      code(await repo.revokeInvitation(invitationId: 'inv-1')),
    ], List.filled(3, AppErrorCode.unauthenticated));
  });
}
