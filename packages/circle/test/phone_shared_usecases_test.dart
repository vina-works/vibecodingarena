import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/set_phone_shared.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

void main() {
  group('SetPhoneShared', () {
    test('délègue avec le bon careRecipientId et la bonne valeur', () async {
      final repo = FakeCareRecipientRepository();
      repo.circleMembers['c1'] = [
        const CircleMember(
          id: 'm1',
          profileId: 'p1',
          role: CircleMemberRole.principal,
          joinedAt: null,
          phoneSharedWithElder: false,
        ),
      ];
      final setPhoneShared = makeSetPhoneShared(repository: repo);

      final res = await setPhoneShared(careRecipientId: 'c1', shared: true);
      expect(repo.setPhoneSharedCalls, 1);
      expect(repo.lastSharedCareRecipientId, 'c1');
      expect(repo.lastShared, isTrue);
      expect(res.when(ok: (m) => m.phoneSharedWithElder, err: (e) => fail(e.message)), isTrue);
    });

    test('transmet l erreur du repository', () async {
      final repo = FakeCareRecipientRepository();
      const expectedError = AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça.");
      repo.setPhoneSharedError = expectedError;
      final setPhoneShared = makeSetPhoneShared(repository: repo);

      final res = await setPhoneShared(careRecipientId: 'c1', shared: true);
      expect(repo.setPhoneSharedCalls, 1);
      expect(res.when(ok: (_) => fail('succès inattendu'), err: (e) => e), expectedError);
    });
  });
}
