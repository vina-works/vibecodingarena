import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

AppError _error<T>(Result<T> r) => r.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

void main() {
  test('crée le proche avec le nom sans espaces autour', () async {
    final repo = FakeCareRecipientRepository();

    final res = await makeCreateCareRecipient(repository: repo)(fullName: '  Simone  ');

    expect(res.isOk, isTrue);
    expect(repo.lastFullName, 'Simone');
  });

  for (final name in ['', '   ']) {
    test('refuse un nom vide (« $name ») sans appeler le repository', () async {
      final repo = FakeCareRecipientRepository();

      final res = await makeCreateCareRecipient(repository: repo)(fullName: name);

      expect(_error(res).code, AppErrorCode.validation);
      expect(_error(res).message, 'Écris le nom de ton proche.');
      expect(repo.createCalls, 0);
    });
  }

  test('refuse un nom de plus de 120 caractères sans appeler le repository', () async {
    final repo = FakeCareRecipientRepository();
    final create = makeCreateCareRecipient(repository: repo);

    expect((await create(fullName: 'a' * 120)).isOk, isTrue);
    // Comme Postgres, on compte les caractères, pas les unités UTF-16.
    expect((await create(fullName: '${'a' * 119}𝄞')).isOk, isTrue);
    expect(_error(await create(fullName: 'a' * 121)).code, AppErrorCode.validation);
    expect(repo.createCalls, 2);
  });
}
