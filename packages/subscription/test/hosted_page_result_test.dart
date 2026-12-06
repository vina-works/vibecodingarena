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

  test("un 404 du relais Supabase (fonction non déployée) ne dit pas que la personne aidée n'existe pas", () {
    final e = _error(
      hostedPageResult(status: 404, body: {'code': 'NOT_FOUND', 'message': 'Requested function was not found'}),
    )!;
    expect(e.code, AppErrorCode.unexpected);
    expect(e.message, isNot(contains('personne aidée')));
  });

  test('un 404 de la fonction elle-même, avec sa phrase, garde sa nature', () {
    final e = _error(hostedPageResult(status: 404, body: {'error': "Cette personne aidée n'existe pas."}))!;
    expect(e.code, AppErrorCode.notFound);
  });

  test("le corps du relais (sans clé error) retombe sur la phrase par défaut du code", () {
    final e = _error(hostedPageResult(status: 401, body: {'message': 'Invalid JWT'}))!;
    expect(e.code, AppErrorCode.unauthenticated);
    expect(e.message, isNot(contains('JWT')));
  });

  test('un message vide retombe sur la phrase par défaut', () {
    final e = _error(hostedPageResult(status: 409, body: {'error': '  '}))!;
    expect(e.code, AppErrorCode.conflict);
    expect(e.message.trim(), isNotEmpty);
  });
}
