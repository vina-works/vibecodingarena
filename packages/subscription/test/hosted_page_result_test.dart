import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/src/data/repositories/supabase_subscription_repository.dart';

Uri? _url(Result<Uri> r) => r.when(ok: (u) => u, err: (_) => null);
AppError? _error(Result<Uri> r) => r.when(ok: (_) => null, err: (e) => e);

void main() {
  test("lit l'adresse de la réponse 200", () {
    final r = hostedPageResult(status: 200, body: {'url': 'https://checkout.stripe.com/c/pay/cs_1'});
    expect(_url(r), Uri.parse('https://checkout.stripe.com/c/pay/cs_1'));
  });

  test('une réponse 200 sans adresse est une erreur inattendue', () {
    for (final body in [
      null,
      <String, Object?>{},
      {'url': ''},
      {'url': 3},
      'texte',
    ]) {
      expect(_error(hostedPageResult(status: 200, body: body))?.code, AppErrorCode.unexpected, reason: '$body');
    }
  });

  test('montre la phrase de la fonction pour une erreur 4xx', () {
    final r = hostedPageResult(status: 403, body: {'error': "Seul l'aidant principal peut s'abonner."});
    expect(_error(r)?.code, AppErrorCode.forbidden);
    expect(_error(r)?.message, "Seul l'aidant principal peut s'abonner.");
  });

  test('chaque code 4xx garde sa nature, avec une phrase par défaut', () {
    final codes = {
      400: AppErrorCode.validation,
      401: AppErrorCode.unauthenticated,
      403: AppErrorCode.forbidden,
      404: AppErrorCode.notFound,
      409: AppErrorCode.conflict,
    };
    codes.forEach((status, code) {
      final e = _error(hostedPageResult(status: status, body: null))!;
      expect((e.code, e.message.isNotEmpty), (code, true), reason: '$status');
    });
  });

  test("ne montre jamais le corps d'une erreur 5xx, qui peut porter une trace", () {
    final e = _error(hostedPageResult(status: 500, body: {'error': 'Error: boom at stripe.js:12'}))!;
    expect(e.code, AppErrorCode.unexpected);
    expect(e.message, isNot(contains('boom')));
  });

  test('un message vide ou qui ne vient pas de la fonction retombe sur la phrase par défaut', () {
    final e = _error(hostedPageResult(status: 409, body: {'error': '  '}))!;
    expect(e.code, AppErrorCode.conflict);
    expect(e.message.trim(), isNotEmpty);
  });
}
