import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/is_principal.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

final _joined = DateTime.utc(2026, 1, 1);

CircleMember _member(String profileId, CircleMemberRole role, {DateTime? joinedAt}) =>
    CircleMember(id: 'ligne-$profileId', profileId: profileId, role: role, joinedAt: joinedAt);

IsPrincipal _isPrincipal(FakeCareRecipientRepository repo, {String? userId = 'moi'}) =>
    makeIsPrincipal(repository: repo, currentUserId: () => userId);

bool _value(Result<bool> result) => result.when(ok: (v) => v, err: (e) => fail('erreur inattendue : ${e.message}'));

void main() {
  test('vrai pour l\'aidant principal qui a rejoint le cercle', () async {
    final repo = FakeCareRecipientRepository()
      ..circleMembers['proche-1'] = [
        _member('moi', CircleMemberRole.principal, joinedAt: _joined),
        _member('autre', CircleMemberRole.membre, joinedAt: _joined),
      ];
    expect(_value(await _isPrincipal(repo)('proche-1')), isTrue);
    expect(repo.lastMembersCareRecipientId, 'proche-1');
  });

  test('faux pour un simple membre', () async {
    final repo = FakeCareRecipientRepository()
      ..circleMembers['proche-1'] = [
        _member('moi', CircleMemberRole.membre, joinedAt: _joined),
        _member('autre', CircleMemberRole.principal, joinedAt: _joined),
      ];
    expect(_value(await _isPrincipal(repo)('proche-1')), isFalse);
  });

  test('faux pour un principal invité qui n\'a pas encore accepté', () async {
    final repo = FakeCareRecipientRepository()
      ..circleMembers['proche-1'] = [_member('moi', CircleMemberRole.principal)];
    expect(_value(await _isPrincipal(repo)('proche-1')), isFalse);
  });

  test('faux quand l\'utilisateur n\'est pas dans le cercle', () async {
    final repo = FakeCareRecipientRepository()
      ..circleMembers['proche-1'] = [_member('autre', CircleMemberRole.principal, joinedAt: _joined)];
    expect(_value(await _isPrincipal(repo)('proche-1')), isFalse);
  });

  test('faux sans utilisateur connecté, sans lire le cercle', () async {
    final repo = FakeCareRecipientRepository()
      ..circleMembers['proche-1'] = [_member('moi', CircleMemberRole.principal, joinedAt: _joined)];
    expect(_value(await _isPrincipal(repo, userId: null)('proche-1')), isFalse);
    expect(_value(await _isPrincipal(repo, userId: '')('proche-1')), isFalse);
    expect(repo.lastMembersCareRecipientId, isNull);
  });

  test('rend l\'erreur de lecture du cercle au lieu de la prendre pour un « non »', () async {
    final repo = FakeCareRecipientRepository()..membersError = const AppError(AppErrorCode.unexpected, 'Illisible.');
    final result = await _isPrincipal(repo)('proche-1');
    expect(result.when(ok: (_) => null, err: (e) => e.message), 'Illisible.');
  });
}
