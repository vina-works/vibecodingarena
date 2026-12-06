import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/circle_invitation.dart';
import 'package:vca_circle/src/domain/usecases/create_circle_invitation.dart';
import 'package:vca_circle/src/domain/usecases/list_pending_invitations.dart';
import 'package:vca_circle/src/domain/usecases/revoke_circle_invitation.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_circle_invitation_repository.dart';

final _now = DateTime.utc(2026, 12, 6, 12);

CircleInvitation _invitation(String id,
        {Duration age = const Duration(hours: 1), DateTime? expiresAt, DateTime? acceptedAt, DateTime? revokedAt}) =>
    CircleInvitation(
      id: id,
      careRecipientId: 'proche-1',
      email: '$id@exemple.fr',
      invitedBy: 'p1',
      createdAt: _now.subtract(age),
      expiresAt: expiresAt ?? _now.add(const Duration(days: 6)),
      acceptedAt: acceptedAt,
      revokedAt: revokedAt,
    );

void main() {
  group('createCircleInvitation', () {
    test('envoie une adresse sans espaces autour et en minuscules', () async {
      final repo = FakeCircleInvitationRepository();
      final res = await makeCreateCircleInvitation(repository: repo)(
          careRecipientId: 'proche-1', email: '  Lea.Martin@Exemple.FR ');
      expect((res.isOk, repo.lastEmail), (true, 'lea.martin@exemple.fr'));
    });

    test('refuse une adresse mal formée sans appeler la base', () async {
      final repo = FakeCircleInvitationRepository();
      final create = makeCreateCircleInvitation(repository: repo);
      for (final email in ['', '   ', 'lea', 'lea@', '@exemple.fr', 'lea@exemple', 'lea martin@exemple.fr',
        'lea@@exemple.fr', '${'a' * 250}@exemple.fr']) {
        final res = await create(careRecipientId: 'proche-1', email: email);
        expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.validation, reason: email);
      }
      expect(repo.createCalls, 0);
    });

    test("rend l'erreur de la base telle quelle", () async {
      const error = AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça.");
      final repo = FakeCircleInvitationRepository()..error = error;
      final res = await makeCreateCircleInvitation(repository: repo)(careRecipientId: 'proche-1', email: 'a@b.fr');
      expect(res.when(ok: (_) => null, err: (e) => e), error);
    });
  });

  group('listPendingInvitations', () {
    test('garde les invitations en attente, la plus récente en premier', () async {
      final repo = FakeCircleInvitationRepository()
        ..invitations.addAll([
          _invitation('ancienne', age: const Duration(days: 2)),
          _invitation('expiree', expiresAt: _now),
          _invitation('acceptee', acceptedAt: _now),
          _invitation('annulee', revokedAt: _now),
          _invitation('recente', age: const Duration(minutes: 5)),
          _invitation('b-meme-heure'),
          _invitation('a-meme-heure'),
        ]);
      final res = await makeListPendingInvitations(repository: repo, now: () => _now)(careRecipientId: 'proche-1');
      expect(
        res.when(ok: (list) => [for (final i in list) i.id], err: (e) => e),
        ['recente', 'a-meme-heure', 'b-meme-heure', 'ancienne'],
      );
      expect(repo.lastListedCareRecipientId, 'proche-1');
    });

    test("rend l'erreur de la base", () async {
      const error = AppError(AppErrorCode.unexpected, 'Raté.');
      final repo = FakeCircleInvitationRepository()..error = error;
      final res = await makeListPendingInvitations(repository: repo, now: () => _now)(careRecipientId: 'proche-1');
      expect(res.when(ok: (_) => null, err: (e) => e), error);
    });
  });

  test("revokeCircleInvitation transmet l'invitation et l'erreur de la base", () async {
    const error = AppError(AppErrorCode.conflict, 'Déjà acceptée.');
    final repo = FakeCircleInvitationRepository();
    final revoke = makeRevokeCircleInvitation(repository: repo);
    expect((await revoke(invitationId: 'inv-1')).isOk, true);
    expect(repo.lastRevokedId, 'inv-1');
    repo.error = error;
    expect((await revoke(invitationId: 'inv-2')).when(ok: (_) => null, err: (e) => e), error);
  });
}
