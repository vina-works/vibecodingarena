import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

AppError _error<T>(Result<T> r) => r.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

void main() {
  test('liste les proches du repository', () async {
    final repo = FakeCareRecipientRepository(
      careRecipients: [const CareRecipient(id: 'proche-1', fullName: 'Simone')],
    );

    final res = await makeListMyCareRecipients(repository: repo)();

    expect(res.when(ok: (list) => [for (final c in list) c.fullName], err: (e) => fail('$e')), ['Simone']);
  });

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
    expect(_error(await create(fullName: 'a' * 121)).code, AppErrorCode.validation);
    expect(repo.createCalls, 1);
  });

  test("transmet l'erreur du repository", () async {
    final repo = FakeCareRecipientRepository(
      createError: const AppError(AppErrorCode.unexpected, "Ton proche n'a pas pu être créé. Réessaie."),
    );

    final res = await makeCreateCareRecipient(repository: repo)(fullName: 'Simone');

    expect(_error(res).message, "Ton proche n'a pas pu être créé. Réessaie.");
  });
}
