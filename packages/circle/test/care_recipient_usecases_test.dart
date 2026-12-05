import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/update_care_recipient_city.dart';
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

  group('ville à la création', () {
    test('enregistre la ville sans espaces autour', () async {
      final repo = FakeCareRecipientRepository();

      final res = await makeCreateCareRecipient(repository: repo)(fullName: 'Simone', city: '  Arras  ');

      expect(res.isOk, isTrue);
      expect(repo.lastCity, 'Arras');
    });

    for (final city in [null, '', '   ']) {
      test('sans ville (« $city »), crée le proche sans ville', () async {
        final repo = FakeCareRecipientRepository();

        final res = await makeCreateCareRecipient(repository: repo)(fullName: 'Simone', city: city);

        expect(res.isOk, isTrue);
        expect(repo.createCalls, 1);
        expect(repo.lastCity, isNull);
      });
    }

    test("refuse une ville d'un caractère ou de plus de 100, sans appeler le repository", () async {
      final repo = FakeCareRecipientRepository();
      final create = makeCreateCareRecipient(repository: repo);

      for (final city in ['A', ' A ', 'a' * 101]) {
        final error = _error(await create(fullName: 'Simone', city: city));
        expect(error.code, AppErrorCode.validation);
        expect(error.message, 'La ville de ton proche fait entre 2 et 100 caractères.');
      }
      expect(repo.createCalls, 0);

      expect((await create(fullName: 'Simone', city: 'Ay')).isOk, isTrue);
      expect((await create(fullName: 'Simone', city: 'a' * 100)).isOk, isTrue);
      // Comme Postgres, on compte les caractères, pas les unités UTF-16.
      expect((await create(fullName: 'Simone', city: '${'a' * 99}𝄞')).isOk, isTrue);
      expect(repo.createCalls, 3);
    });

    test("un nom vide l'emporte sur la ville", () async {
      final repo = FakeCareRecipientRepository();

      final res = await makeCreateCareRecipient(repository: repo)(fullName: ' ', city: 'A');

      expect(_error(res).message, 'Écris le nom de ton proche.');
    });
  });

  group('modifier la ville', () {
    const simone = CareRecipient(id: 'proche-1', fullName: 'Simone', city: 'Arras');

    test('change la ville, sans espaces autour, et rend la fiche à jour', () async {
      final repo = FakeCareRecipientRepository(careRecipients: [simone]);

      final res = await makeUpdateCareRecipientCity(repository: repo)(careRecipientId: 'proche-1', city: ' Lille ');

      expect(res.when(ok: (c) => c.city, err: (e) => fail(e.message)), 'Lille');
      expect(repo.lastUpdateCareRecipientId, 'proche-1');
      expect(repo.lastCity, 'Lille');
    });

    test('un champ vide efface la ville', () async {
      final repo = FakeCareRecipientRepository(careRecipients: [simone]);

      final res = await makeUpdateCareRecipientCity(repository: repo)(careRecipientId: 'proche-1', city: '  ');

      expect(res.isOk, isTrue);
      expect(repo.updateCityCalls, 1);
      expect(repo.lastCity, isNull);
    });

    test('refuse une ville de mauvaise longueur sans appeler le repository', () async {
      final repo = FakeCareRecipientRepository(careRecipients: [simone]);
      final update = makeUpdateCareRecipientCity(repository: repo);

      expect(_error(await update(careRecipientId: 'proche-1', city: 'A')).code, AppErrorCode.validation);
      expect(_error(await update(careRecipientId: 'proche-1', city: 'a' * 101)).code, AppErrorCode.validation);
      expect(repo.updateCityCalls, 0);
    });

    test("rend l'erreur du repository telle quelle", () async {
      const forbidden = AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça.");
      final repo = FakeCareRecipientRepository(careRecipients: [simone], updateCityError: forbidden);

      final res = await makeUpdateCareRecipientCity(repository: repo)(careRecipientId: 'proche-1', city: 'Lille');

      expect(_error(res), forbidden);
    });
  });
}
