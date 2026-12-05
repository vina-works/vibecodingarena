import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/usecases/create_elder_account.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_elder_account_repository.dart';

void main() {
  final repo = FakeElderAccountRepository();
  final create = makeCreateElderAccount(repository: repo);
  Future<Result<String>> send(String email, String password) =>
      create(careRecipientId: 'proche-1', email: email, password: password);
  Future<AppError> refused(String email, String password) async =>
      (await send(email, password)).when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

  setUp(() => repo
    ..calls = 0
    ..error = null);

  test("envoie l'e-mail sans espaces autour et le mot de passe tel quel", () async {
    final res = await send(' simone@exemple.fr ', ' secret12 ');

    expect(res.when(ok: (id) => id, err: (e) => fail(e.message)), 'compte-1');
    expect(repo.last, ('proche-1', 'simone@exemple.fr', ' secret12 '));
  });

  test('refuse un e-mail invalide ou un mot de passe trop court sans appeler le repository', () async {
    for (final email in ['', '   ', 'simone', 'simone@exemple', 'si mone@exemple.fr']) {
      final error = await refused(email, 'secret12');
      expect((error.code, error.message), (AppErrorCode.validation, invalidElderEmailError.message), reason: email);
    }
    expect(await refused('simone@exemple.fr', ''), emptyElderPasswordError);
    expect((await refused('simone@exemple.fr', '1234567')).message, 'Le mot de passe fait au moins 8 caractères.');
    expect(repo.calls, 0);

    expect((await send('simone@exemple.fr', '12345678')).isOk, isTrue);
  });

  test("transmet l'erreur du repository", () async {
    repo.error = const AppError(AppErrorCode.conflict, 'Ce proche a déjà un compte Aîné.');

    expect(await refused('simone@exemple.fr', 'secret12'), repo.error);
  });
}
