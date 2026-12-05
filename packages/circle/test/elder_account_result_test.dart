import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_elder_account_repository.dart';
import 'package:vca_shared/vca_shared.dart';

AppError _error(int status, [Object? body]) =>
    elderAccountResult(status: status, body: body).when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

void main() {
  test('201 avec account_id : retourne l\'identifiant du compte, sinon une phrase', () {
    final res = elderAccountResult(status: 201, body: {'account_id': 'compte-1'});
    expect(res.when(ok: (id) => id, err: (e) => fail(e.message)), 'compte-1');

    for (final body in [null, '', <String, dynamic>{}, {'account_id': 42}]) {
      expect(_error(201, body).code, AppErrorCode.unexpected);
    }
  });

  const defaults = {
    400: (AppErrorCode.validation, "Vérifie l'adresse e-mail et le mot de passe."),
    401: (AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.'),
    403: (AppErrorCode.forbidden, "Seul l'aidant principal peut créer le compte Aîné."),
    409: (AppErrorCode.conflict, 'Ce proche a déjà un compte Aîné, ou cet e-mail est déjà pris.'),
  };

  for (final MapEntry(key: status, value: (code, message)) in defaults.entries) {
    test('$status : le message de la fonction, sinon une phrase par défaut', () {
      final error = _error(status, {'message': ' Une phrase de la fonction. '});
      expect((error.code, error.message), (code, 'Une phrase de la fonction.'));

      for (final body in [null, 'Bad Request', {'message': '  '}, {'message': 3}]) {
        final fallback = _error(status, body);
        expect((fallback.code, fallback.message), (code, message));
      }
    });
  }

  test('un autre code donne une phrase générique, même avec un message', () {
    for (final status in [500, 502]) {
      final error = _error(status, {'message': 'Error: stack trace'});
      expect((error.code, error.message), (AppErrorCode.unexpected, "Le compte Aîné n'a pas pu être créé. Réessaie."));
    }
  });
}
