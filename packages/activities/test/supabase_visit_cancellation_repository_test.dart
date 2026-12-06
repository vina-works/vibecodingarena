import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_visit_cancellation_repository.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final List<http.BaseRequest> requests = [];
  final List<String> bodies = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    bodies.add(await request.finalize().bytesToString());
    final (status, body) = responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

const _session = {
  'access_token':
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJleHAiOjE5ODM4MTI5OTZ9.sig',
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-1',
  'user': {
    'id': 'user-1',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'aine@example.test',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'created_at': '2026-12-05T00:00:00Z',
  },
};

void main() {
  Future<(SupabaseVisitCancellationRepository, _FakeHttp)> repo(
    List<(int, Object?)> responses,
  ) async {
    final fake = _FakeHttp([(200, _session), ...responses]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: fake,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
    return (SupabaseVisitCancellationRepository(client), fake);
  }

  Map<String, Object?> dbError(String code, String message) => {
    'code': code,
    'message': message,
    'details': null,
    'hint': null,
  };

  test("appelle la fonction cancel_visit avec l'identifiant", () async {
    final (r, fake) = await repo([(200, null)]);

    final res = await r.cancelVisit(registrationId: 'reg-1');

    expect(res.isOk, isTrue);
    expect(fake.requests.last.method, 'POST');
    expect(fake.requests.last.url.path, endsWith('/rpc/cancel_visit'));
    expect(fake.bodies.last, contains('"p_registration_id":"reg-1"'));
  });

  test(
    'une règle de la fonction rend sa phrase, déjà au vouvoiement',
    () async {
      final (r, _) = await repo([
        (400, dbError('22023', 'Cette visite est déjà passée.')),
      ]);

      final res = await r.cancelVisit(registrationId: 'reg-1');

      expect(
        res.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation,
      );
      expect(
        res.when(ok: (_) => null, err: (e) => e.message),
        'Cette visite est déjà passée.',
      );
    },
  );

  test("une visite inconnue ou d'un autre rend « n'existe plus »", () async {
    final (r, _) = await repo([
      (404, dbError('P0002', "Cette visite n'existe plus.")),
    ]);

    final res = await r.cancelVisit(registrationId: 'reg-1');

    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.notFound,
    );
    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      "Cette visite n'existe plus.",
    );
  });

  test(
    "sans droit sur la fonction : une phrase, jamais le message technique",
    () async {
      final (r, _) = await repo([
        (403, dbError('42501', 'permission denied for function cancel_visit')),
      ]);

      final res = await r.cancelVisit(registrationId: 'reg-1');

      expect(
        res.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.unauthenticated,
      );
      expect(
        res.when(ok: (_) => null, err: (e) => e.message),
        "Votre session a pris fin. Reconnectez-vous puis réessayez.",
      );
    },
  );

  test('un accès suspendu rend sa phrase, pas « reconnectez-vous »', () async {
    final (r, _) = await repo([
      (403, dbError('42501', 'Votre accès est suspendu.')),
    ]);

    final res = await r.cancelVisit(registrationId: 'reg-1');

    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.forbidden,
    );
    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      'Votre accès est suspendu.',
    );
  });

  test('une session expirée demande de se reconnecter', () async {
    final (r, _) = await repo([(401, dbError('PGRST301', 'JWT expired'))]);

    final res = await r.cancelVisit(registrationId: 'reg-1');

    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );
  });

  test('un échec du réseau devient une phrase au vouvoiement', () async {
    final (r, _) = await repo([
      (500, {'message': 'boom'}),
    ]);

    final res = await r.cancelVisit(registrationId: 'reg-1');

    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      "L'annulation n'a pas pu se faire. Réessayez.",
    );
  });
}
