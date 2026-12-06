import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_circle/src/data/repositories/supabase_phone_sharing_repository.dart';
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

Future<(SupabasePhoneSharingRepository, _FakeHttp)> _signedIn(List<(int, Object?)> responses) async {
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
  return (SupabasePhoneSharingRepository(client), server);
}

void main() {
  group('myPhoneSharing', () {
    test('lit son rôle et son choix sur sa propre ligne du cercle', () async {
      final (repo, server) = await _signedIn([
        (200, {'role': 'principal', 'joined_at': '2026-12-05T10:00:00Z', 'phone_shared_with_elder': true}),
      ]);

      final res = await repo.myPhoneSharing(careRecipientId: 'proche-1');

      final sharing = res.when(ok: (v) => v, err: (e) => fail(e.message));
      expect(sharing.isPrincipal, isTrue);
      expect(sharing.shared, isTrue);
      final (method, url, _) = server.requests.single;
      expect(method, 'GET');
      expect(url.path, '/rest/v1/circle_members');
      expect(url.queryParameters['care_recipient_id'], 'eq.proche-1');
      expect(url.queryParameters['profile_id'], 'eq.user-1');
    });

    test("un simple membre n'est pas l'aidant principal", () async {
      final (repo, _) = await _signedIn([
        (200, {'role': 'membre', 'joined_at': '2026-12-05T10:00:00Z', 'phone_shared_with_elder': false}),
      ]);

      final sharing = (await repo.myPhoneSharing(careRecipientId: 'proche-1')).when(ok: (v) => v, err: (e) => fail(e.message));
      expect(sharing.isPrincipal, isFalse);
    });

    test("un aidant principal pas encore entré n'est pas compté, comme pour my_sos_contact()", () async {
      final (repo, _) = await _signedIn([
        (200, {'role': 'principal', 'joined_at': null, 'phone_shared_with_elder': false}),
      ]);

      final sharing = (await repo.myPhoneSharing(careRecipientId: 'proche-1')).when(ok: (v) => v, err: (e) => fail(e.message));
      expect(sharing.isPrincipal, isFalse);
    });
  });

  test('sans ligne dans ce cercle : ni principal, ni partagé', () async {
    final (repo, _) = await _signedIn([(200, null)]);

    final sharing =
        (await repo.myPhoneSharing(careRecipientId: 'proche-1')).when(ok: (v) => v, err: (e) => fail(e.message));
    expect(sharing.isPrincipal, isFalse);
    expect(sharing.shared, isFalse);
  });

  group('setPhoneSharedWithElder', () {
    test('écrit son choix sur sa propre ligne du cercle', () async {
      final (repo, server) = await _signedIn([
        (200, [{'profile_id': 'user-1'}]),
      ]);

      final res = await repo.setPhoneSharedWithElder(careRecipientId: 'proche-1', shared: true);

      expect(res.isOk, isTrue);
      final (method, url, body) = server.requests.single;
      expect(method, 'PATCH');
      expect(url.path, '/rest/v1/circle_members');
      expect(url.queryParameters['care_recipient_id'], 'eq.proche-1');
      expect(url.queryParameters['profile_id'], 'eq.user-1');
      expect(jsonDecode(body), {'phone_shared_with_elder': true});
    });

    test("aucune ligne touchée n'est pas un succès", () async {
      final (repo, _) = await _signedIn([(200, <Object>[])]);

      final res = await repo.setPhoneSharedWithElder(careRecipientId: 'proche-1', shared: true);

      expect(
        res.when(ok: (_) => fail('succès inattendu'), err: (e) => e.message),
        "Ton choix n'a pas pu être enregistré. Réessaie.",
      );
    });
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

    final res = await SupabasePhoneSharingRepository(client).myPhoneSharing(careRecipientId: 'proche-1');

    expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.unauthenticated);
    expect(server.requests, isEmpty);
  });
}
