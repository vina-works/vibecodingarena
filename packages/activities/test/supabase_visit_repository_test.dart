import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_visit_repository.dart';
import 'package:vca_shared/vca_shared.dart';

// Un faux client HTTP capte l'appel RPC : on vérifie le nom de la fonction et ses
// clés. Les règles de `propose_visit` sont vérifiées par les tests pgTAP.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.status, this.body);

  final int status;
  final Object? body;
  final List<http.BaseRequest> requests = [];
  final List<String> bodies = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    bodies.add(await request.finalize().bytesToString());
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

SupabaseClient _client(http.Client httpClient) =>
    SupabaseClient('https://example.test', 'cle-publishable-de-test', httpClient: httpClient);

void main() {
  test('appelle la fonction propose_visit avec ses clés, en UTC, le lieu nul quand il manque', () async {
    final http = _FakeHttp(200, '5a000000-0000-0000-0000-000000000001');
    final client = _client(http);
    addTearDown(client.dispose);

    final res = await SupabaseVisitRepository(client).proposeVisit(
      careRecipientId: 'proche-1',
      startsAt: DateTime.utc(2026, 12, 8, 14),
      endsAt: DateTime.utc(2026, 12, 8, 15),
      message: 'Je viens avec des gâteaux.',
      location: null,
    );

    expect(res.isOk, isTrue);
    expect(http.requests.single.url.path, endsWith('/rest/v1/rpc/propose_visit'));
    expect(jsonDecode(http.bodies.single), {
      'p_care_recipient_id': 'proche-1',
      'p_starts_at': '2026-12-08T14:00:00.000Z',
      'p_ends_at': '2026-12-08T15:00:00.000Z',
      'p_description': 'Je viens avec des gâteaux.',
      'p_location': null,
    });
  });

  test('rend la phrase de la base quand la fonction refuse', () async {
    final http = _FakeHttp(400, {'code': '22023', 'message': 'La visite doit commencer plus tard.'});
    final client = _client(http);
    addTearDown(client.dispose);

    final res = await SupabaseVisitRepository(client).proposeVisit(
      careRecipientId: 'proche-1',
      startsAt: DateTime.utc(2026, 12, 8, 14),
      endsAt: DateTime.utc(2026, 12, 8, 15),
      message: '',
      location: null,
    );

    expect(res.when(ok: (_) => null, err: (e) => e.message), 'La visite doit commencer plus tard.');
  });

  test('une session absente ou expirée n\'est pas un refus du cercle', () {
    final e = proposeVisitErrorFrom(
      const PostgrestException(message: 'Connecte-toi pour proposer une visite.', code: '42501'),
    );

    expect(e.code, AppErrorCode.unauthenticated);
    expect(e.message, "Tu n'es plus connecté. Reconnecte-toi puis réessaie.");
  });

  test('l\'accès suspendu du cercle est rendu dans la phrase de la base', () {
    final e = proposeVisitErrorFrom(
      const PostgrestException(message: "L'accès de ce cercle est suspendu.", code: 'P0001'),
    );

    expect(e.code, AppErrorCode.forbidden);
    expect(e.message, "L'accès de ce cercle est suspendu.");
  });

  test('le refus de la base devient une interdiction en phrase', () {
    final e = proposeVisitErrorFrom(
      const PostgrestException(message: 'forbidden', code: '42501'),
    );

    expect(e.code, AppErrorCode.forbidden);
    expect(
      e.message,
      "Tu ne peux pas proposer de visite à ce proche : tu n'es pas dans son cercle.",
    );
  });

  test('une règle de la base est rendue dans sa phrase', () {
    final e = proposeVisitErrorFrom(
      const PostgrestException(
        message: 'La visite doit commencer plus tard.',
        code: '22023',
      ),
    );

    expect(e.code, AppErrorCode.validation);
    expect(e.message, 'La visite doit commencer plus tard.');
  });

  test('toute autre erreur devient une phrase générique, jamais une trace', () {
    for (final error in [
      const PostgrestException(message: 'boom', code: '23503'),
      Exception('réseau'),
    ]) {
      final e = proposeVisitErrorFrom(error);
      expect(e.code, AppErrorCode.unexpected);
      expect(e.message, "La proposition n'a pas pu partir. Réessaie.");
    }
  });
}
