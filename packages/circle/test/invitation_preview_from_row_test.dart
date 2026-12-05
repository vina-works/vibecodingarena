import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_circle/src/data/repositories/supabase_invitation_acceptance_repository.dart';
import 'package:vca_circle/src/domain/entities/invitation_preview.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  test("lit l'aperçu rendu par circle_invitation_preview", () {
    final p = invitationPreviewFromRow({
      'status': 'valid',
      'care_recipient_name': 'Mamie',
      'inviter_name': 'Léa',
      'expires_at': '2026-12-13T10:00:00+00:00',
    });
    expect(
      (p.status, p.careRecipientName, p.inviterName, p.expiresAt),
      (InvitationStatus.valid, 'Mamie', 'Léa', DateTime.utc(2026, 12, 13, 10)),
    );
  });

  test("lit chaque statut de l'aperçu, sans nom ni date quand la base n'en rend pas", () {
    const statuses = {
      'valid': InvitationStatus.valid,
      'expired': InvitationStatus.expired,
      'used': InvitationStatus.used,
      'revoked': InvitationStatus.revoked,
      'already_member': InvitationStatus.alreadyMember,
      'unknown': InvitationStatus.unknown,
    };
    for (final MapEntry(:key, :value) in statuses.entries) {
      final p = invitationPreviewFromRow({
        'status': key,
        'care_recipient_name': null,
        'inviter_name': null,
        'expires_at': null,
      });
      expect((p.status, p.careRecipientName, p.inviterName, p.expiresAt), (value, null, null, null), reason: key);
    }
  });

  test("un statut hors de l'aperçu lève une erreur", () {
    for (final status in ['joined', 'alreadyMember', 'autre', null]) {
      expect(() => invitationPreviewFromRow({'status': status}), throwsFormatException, reason: '$status');
    }
  });

  test("lit chaque résultat de l'acceptation", () {
    const statuses = {
      'joined': InvitationStatus.joined,
      'already_member': InvitationStatus.alreadyMember,
      'expired': InvitationStatus.expired,
      'used': InvitationStatus.used,
      'revoked': InvitationStatus.revoked,
      'unknown': InvitationStatus.unknown,
    };
    for (final MapEntry(:key, :value) in statuses.entries) {
      final o = acceptOutcomeFromRow({'status': key, 'care_recipient_id': 'proche-1'});
      expect((o.status, o.careRecipientId), (value, 'proche-1'), reason: key);
    }
    expect(acceptOutcomeFromRow({'status': 'unknown', 'care_recipient_id': null}).careRecipientId, isNull);
  });

  test("un statut hors de l'acceptation lève une erreur", () {
    for (final status in ['valid', 'autre', null]) {
      expect(() => acceptOutcomeFromRow({'status': status}), throwsFormatException, reason: '$status');
    }
  });

  test('traduit les erreurs de la base en phrases', () {
    const fallback = AppError(AppErrorCode.unexpected, 'Raté.');
    AppError of(Object error) => invitationAcceptanceErrorFrom(error, fallback);
    expect(of(const PostgrestException(message: 'permission denied', code: '42501')).code, AppErrorCode.forbidden);
    expect([of(const PostgrestException(message: 'x', code: '23505')), of(StateError('vide'))], [fallback, fallback]);
  });

  test("sans session, ni aperçu ni acceptation n'appellent la base", () async {
    final client = SupabaseClient('https://example.test', 'cle-publishable-de-test');
    addTearDown(client.dispose);
    final repo = SupabaseInvitationAcceptanceRepository(client);
    const token = 'Ab9_-xYz0123456789abcdefghijklmnopqrstuvwxy';
    final preview = await repo.previewInvitation(token: token);
    final accept = await repo.acceptInvitation(token: token);
    AppErrorCode? code(Result<Object> r) => r.when(ok: (_) => null, err: (e) => e.code);
    expect([code(preview), code(accept)], [AppErrorCode.unauthenticated, AppErrorCode.unauthenticated]);
  });
}
