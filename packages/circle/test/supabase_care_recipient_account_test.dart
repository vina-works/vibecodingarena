import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_circle/src/data/repositories/supabase_care_recipient_repository.dart';

/// Faux serveur : rend les réponses dans l'ordre et garde les requêtes reçues.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<Object?> responses;
  final requests = <Uri>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request.url);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(responses.removeAt(0)))),
      200,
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

void main() {
  test('la liste lit account_id pour savoir quelle personne aidée a déjà un compte Aîné', () async {
    final server = _FakeHttp([
      _sessionPayload,
      <Object?>[],
      [
        {'id': 'proche-1', 'full_name': 'Jeanne', 'city': null, 'interests': <String>[], 'account_id': 'compte-1'},
        {'id': 'proche-2', 'full_name': 'Simone', 'city': null, 'interests': <String>[], 'account_id': null},
      ],
    ]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: server,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
    server.requests.clear();

    final res = await SupabaseCareRecipientRepository(client).listMyCareRecipients();

    final careRecipients = res.when(ok: (l) => l, err: (e) => fail(e.message));
    expect([for (final c in careRecipients) (c.id, c.hasElderAccount)], [('proche-1', true), ('proche-2', false)]);
    final select = server.requests.last.queryParameters['select'];
    expect(select, contains('account_id'));
  });
}
