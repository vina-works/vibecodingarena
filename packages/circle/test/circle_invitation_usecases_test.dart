import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_circle_invitation_repository.dart';
import 'package:vca_circle/src/domain/usecases/accept_circle_invitation.dart';
import 'package:vca_circle/src/domain/usecases/invite_to_circle.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_circle_invitation_repository.dart';

AppError _err<T>(Result<T> res) => res.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

void main() {
  group('inviter un proche', () {
    test("l'adresse part nettoyée de ses espaces", () async {
      final repo = FakeCircleInvitationRepository();
      final res = await makeInviteToCircle(repository: repo)(careRecipientId: 'proche-1', email: '  lea@exemple.fr ');
      expect(res.isOk, isTrue);
      expect(repo.invited, [('proche-1', 'lea@exemple.fr')]);
    });

    test('une adresse invalide est refusée sans rien envoyer', () async {
      final repo = FakeCircleInvitationRepository();
      for (final email in ['', 'lea', 'lea@exemple', 'le a@exemple.fr']) {
        final res = await makeInviteToCircle(repository: repo)(careRecipientId: 'proche-1', email: email);
        expect(_err(res).message, invalidInviteeEmailError.message);
      }
      expect(repo.invited, isEmpty);
    });
  });

  group("accepter l'invitation", () {
    test('le jeton part au repository, qui rend la personne aidée', () async {
      final repo = FakeCircleInvitationRepository();
      final res = await makeAcceptCircleInvitation(repository: repo)(' jeton ');
      expect(res.when(ok: (id) => id, err: (e) => fail(e.message)), 'proche-1');
      expect(repo.accepted, ['jeton']);
    });

    test('un jeton vide est refusé sans appel', () async {
      final repo = FakeCircleInvitationRepository();
      expect(_err(await makeAcceptCircleInvitation(repository: repo)('  ')).code, AppErrorCode.validation);
      expect(repo.accepted, isEmpty);
    });
  });

  group('réponses du serveur', () {
    test("l'envoi : 201 réussit, chaque code a sa phrase, 500 ne montre pas le message", () {
      expect(invitationSentResult(status: 201).isOk, isTrue);
      final conflict = _err(invitationSentResult(status: 409, body: {'message': ' Déjà dans le cercle. '}));
      expect((conflict.code, conflict.message), (AppErrorCode.conflict, 'Déjà dans le cercle.'));
      expect(_err(invitationSentResult(status: 403)).code, AppErrorCode.forbidden);
      expect(_err(invitationSentResult(status: 500, body: {'message': 'trace'})).message, isNot(contains('trace')));
    });

    test("l'acceptation : chaque erreur de la base devient une phrase", () {
      expect(acceptanceError('P0002').code, AppErrorCode.notFound);
      expect(acceptanceError('P0001').message, contains('expiré'));
      expect(acceptanceError('42501').code, AppErrorCode.forbidden);
      expect(acceptanceError('XX000').code, AppErrorCode.unexpected);
    });
  });
}
