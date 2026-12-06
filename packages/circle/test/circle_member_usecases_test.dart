import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

CircleMember _member(String id, CircleMemberRole role, [String? fullName]) =>
    CircleMember(id: id, profileId: 'profil-$id', role: role, joinedAt: null, displayName: fullName);

/// Les identifiants des membres dans l'ordre rendu par le use case.
Future<List<String>> _sortedIds(List<CircleMember> members) async {
  final repo = FakeCareRecipientRepository()..circleMembers['proche-1'] = members;
  final res = await makeListCircleMembers(repository: repo)(careRecipientId: 'proche-1');
  expect(repo.lastMembersCareRecipientId, 'proche-1');
  return res.when(ok: (list) => [for (final m in list) m.id], err: (e) => fail('erreur inattendue : ${e.message}'));
}

void main() {
  test('met le principal en premier, puis trie par nom, les membres sans nom à la fin', () async {
    expect(
      await _sortedIds([
        _member('sans-nom', CircleMemberRole.membre),
        _member('zoe', CircleMemberRole.membre, 'Zoé'),
        _member('bruno', CircleMemberRole.membre, 'bruno'),
        _member('yann', CircleMemberRole.principal, 'Yann'),
        _member('alice', CircleMemberRole.membre, 'Alice'),
      ]),
      ['yann', 'alice', 'bruno', 'zoe', 'sans-nom'],
    );
    // Un principal sans nom reste devant les membres.
    expect(
      await _sortedIds([_member('alice', CircleMemberRole.membre, 'Alice'), _member('p', CircleMemberRole.principal)]),
      ['p', 'alice'],
    );
  });

  test('trie les noms accentués à leur place, pas après le Z', () async {
    expect(
      await _sortedIds([
        _member('zoe', CircleMemberRole.membre, 'Zoé'),
        _member('emile', CircleMemberRole.membre, 'Émile'),
        _member('denis', CircleMemberRole.membre, 'Denis'),
        _member('elodie', CircleMemberRole.membre, 'élodie'),
      ]),
      ['denis', 'elodie', 'emile', 'zoe'],
    );
  });

  // Le tri prend la table d'accents du noyau partagé (#147), qui connaît aussi ò.
  test('trie « Òscar » avant « Paul »', () async {
    expect(
      await _sortedIds([
        _member('paul', CircleMemberRole.membre, 'Paul'),
        _member('oscar', CircleMemberRole.membre, 'Òscar'),
      ]),
      ['oscar', 'paul'],
    );
  });

  test('trie sur le pseudo quand le nom complet manque', () async {
    expect(
      await _sortedIds([
        _member('zoe', CircleMemberRole.membre, 'Zoé'),
        const CircleMember(id: 'pseudo', profileId: 'p', role: CircleMemberRole.membre, joinedAt: null, displayName: 'Bob'),
      ]),
      ['pseudo', 'zoe'],
    );
  });

  test('retourne une liste vide quand le cercle n\'a aucun membre lisible', () async {
    expect(await _sortedIds([]), isEmpty);
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(AppErrorCode.unexpected, "Les membres n'ont pas pu se charger. Réessaie.");
    final repo = FakeCareRecipientRepository()..membersError = error;

    final res = await makeListCircleMembers(repository: repo)(careRecipientId: 'proche-1');

    expect(res.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e), error);
  });

  test('le nom montré est le pseudo, même quand le nom complet est rempli', () {
    const member = CircleMember(
      id: 'm1',
      profileId: 'p1',
      role: CircleMemberRole.membre, joinedAt: null,
      fullName: 'Simone Martin',
      displayName: 'Simo',
    );
    expect(member.name, 'Simo');
    const sansPseudo = CircleMember(id: 'm2', profileId: 'p2', role: CircleMemberRole.membre, joinedAt: null, fullName: 'Paul');
    expect(sansPseudo.name, isNull);
  });
}
