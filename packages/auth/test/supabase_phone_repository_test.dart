import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux serveur : rend les réponses dans l'ordre et garde les requêtes reçues.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final requests = <(String method, Uri url, String body)>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().bytesToString();
    requests.add((request.method, request.url, body));
    final (status, payload) = responses.removeAt(0);
    if (payload is Exception) throw payload;
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(payload))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

String _fakeJwt() {
  String encode(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({'sub': 'user-1', 'exp': 1983812996})}.sig';
}

final _sessionPayload = {
  'access_token': _fakeJwt(),
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-1',
  'user': {
    'id': 'user-1',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'a@b.fr',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'created_at': '2026-12-05T00:00:00Z',
  },
};

const _oneRow = [
  {'id': 'user-1'},
];

Future<(MyPhoneUseCases, _FakeHttp)> _signedIn(List<(int, Object?)> responses) async {
  final server = _FakeHttp([(200, _sessionPayload), ...responses]);
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: server,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
  server.requests.clear();
  return (composeMyPhone(client), server);
}

void main() {
  test('lit son numéro par my_phone()', () async {
    final (phone, server) = await _signedIn([(200, '0612345678')]);

    final res = await phone.getMyPhone();

    expect(res.when(ok: (v) => v, err: (e) => fail(e.message)), '0612345678');
    expect(server.requests.single.$1, 'POST');
    expect(server.requests.single.$2.path, '/rest/v1/rpc/my_phone');
  });

  test('enregistre le numéro nettoyé sur sa propre ligne de profiles', () async {
    final (phone, server) = await _signedIn([(200, _oneRow)]);

    final res = await phone.updateMyPhone('06 12 34 56 78');

    expect(res.isOk, isTrue);
    final (method, url, body) = server.requests.single;
    expect(method, 'PATCH');
    expect(url.path, '/rest/v1/profiles');
    expect(url.queryParameters['id'], 'eq.user-1');
    expect(jsonDecode(body), {'phone': '0612345678'});
    expect(url.queryParameters['select'], 'id');
  });

  test('un champ vide envoie un null explicite pour effacer le numéro', () async {
    final (phone, server) = await _signedIn([(200, _oneRow)]);

    expect((await phone.updateMyPhone('  ')).isOk, isTrue);
    expect(jsonDecode(server.requests.single.$3), {'phone': null});
  });

  test("une erreur de la base devient une phrase, sans trace", () async {
    final (phone, _) = await _signedIn([
      (500, {'message': 'boom', 'code': 'XX000'}),
    ]);

    final res = await phone.updateMyPhone('0612345678');

    expect(
      res.when(ok: (_) => fail('succès inattendu'), err: (e) => e.message),
      "Ton numéro n'a pas pu être enregistré. Réessaie.",
    );
  });

  test("une mise à jour qui ne touche aucune ligne n'est pas un succès", () async {
    final (phone, _) = await _signedIn([(200, <Object>[])]);

    final res = await phone.updateMyPhone('0612345678');

    expect(
      res.when(ok: (_) => fail('succès inattendu'), err: (e) => e.message),
      "Ton numéro n'a pas pu être enregistré. Réessaie.",
    );
  });

  test('une session expirée côté base dit de se reconnecter', () async {
    final (phone, _) = await _signedIn([
      (401, {'message': 'JWT expired', 'code': 'PGRST303'}),
      (401, {'message': 'JWT expired', 'code': 'PGRST303'}),
    ]);

    for (final res in [await phone.updateMyPhone('0612345678'), await phone.getMyPhone()]) {
      expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.unauthenticated);
      expect(res.when(ok: (_) => null, err: (e) => e.message), contains('Reconnecte-toi'));
    }
  });

  test('une AuthException dit de se reconnecter', () async {
    final (phone, _) = await _signedIn([(0, const AuthException('refresh impossible'))]);

    final res = await phone.updateMyPhone('0612345678');

    expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.unauthenticated);
  });

  test('sans session, rien ne part et la phrase dit de se reconnecter', () async {
    final server = _FakeHttp([]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: server,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    final res = await composeMyPhone(client).getMyPhone();

    expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.unauthenticated);
    expect(server.requests, isEmpty);
  });
}
