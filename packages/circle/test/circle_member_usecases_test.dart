import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

CircleMember _member(String id, CircleMemberRole role, [String? fullName]) =>
    CircleMember(id: id, profileId: 'profil-$id', role: role, fullName: fullName);

List<String> _ids(Result<List<CircleMember>> r) =>
    r.when(ok: (members) => [for (final m in members) m.id], err: (e) => fail('erreur inattendue : ${e.message}'));

void main() {
  test('met le principal en premier, puis trie par nom, les membres sans nom à la fin', () async {
    final repo = FakeCareRecipientRepository();
    repo.circleMembers['proche-1'] = [
      _member('sans-nom', CircleMemberRole.membre),
      _member('zoe', CircleMemberRole.membre, 'Zoé'),
      _member('bruno', CircleMemberRole.membre, 'bruno'),
      _member('yann', CircleMemberRole.principal, 'Yann'),
      _member('alice', CircleMemberRole.membre, 'Alice'),
    ];

    final res = await makeListCircleMembers(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), ['yann', 'alice', 'bruno', 'zoe', 'sans-nom']);
    expect(repo.lastMembersCareRecipientId, 'proche-1');
  });

  test('trie les noms accentués à leur place, pas après le Z', () async {
    final repo = FakeCareRecipientRepository();
    repo.circleMembers['proche-1'] = [
      _member('zoe', CircleMemberRole.membre, 'Zoé'),
      _member('emile', CircleMemberRole.membre, 'Émile'),
      _member('denis', CircleMemberRole.membre, 'Denis'),
      _member('elodie', CircleMemberRole.membre, 'élodie'),
    ];

    final res = await makeListCircleMembers(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), ['denis', 'elodie', 'emile', 'zoe']);
  });

  test('trie sur le pseudo quand le nom complet manque', () async {
    final repo = FakeCareRecipientRepository();
    repo.circleMembers['proche-1'] = [
      _member('zoe', CircleMemberRole.membre, 'Zoé'),
      const CircleMember(id: 'pseudo', profileId: 'p', role: CircleMemberRole.membre, displayName: 'Bob'),
    ];

    final res = await makeListCircleMembers(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), ['pseudo', 'zoe']);
  });

  test('un principal sans nom passe quand même avant les membres', () async {
    final repo = FakeCareRecipientRepository();
    repo.circleMembers['proche-1'] = [
      _member('alice', CircleMemberRole.membre, 'Alice'),
      _member('principal', CircleMemberRole.principal),
    ];

    final res = await makeListCircleMembers(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), ['principal', 'alice']);
  });

  test('retourne une liste vide quand le cercle n\'a aucun membre lisible', () async {
    final res = await makeListCircleMembers(repository: FakeCareRecipientRepository())(careRecipientId: 'proche-1');

    expect(_ids(res), isEmpty);
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(AppErrorCode.unexpected, "Les membres n'ont pas pu se charger. Réessaie.");
    final repo = FakeCareRecipientRepository()..membersError = error;

    final res = await makeListCircleMembers(repository: repo)(careRecipientId: 'proche-1');

    expect(res.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e), error);
  });
}
