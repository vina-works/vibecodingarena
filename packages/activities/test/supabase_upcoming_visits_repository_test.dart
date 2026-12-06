import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_upcoming_visits_repository.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final List<http.BaseRequest> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    await request.finalize().bytesToString();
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

Map<String, Object?> _row(
  String id,
  String title,
  String startsAt, {
  String? location,
}) => {
  'id': id,
  'activities': {
    'title': title,
    'starts_at': startsAt,
    'ends_at': DateTime.parse(
      startsAt,
    ).add(const Duration(hours: 1)).toIso8601String(),
    'location': location,
  },
};

void main() {
  // Une heure locale, comme DateTime.now() : le repository doit la passer en UTC.
  final now = DateTime(2026, 12, 6, 11);

  Future<(SupabaseUpcomingVisitsRepository, _FakeHttp)> repo(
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
    return (SupabaseUpcomingVisitsRepository(client, now: () => now), fake);
  }

  test('sans session : unauthenticated', () async {
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    final res = await SupabaseUpcomingVisitsRepository(
      client,
    ).upcomingVisits(careRecipientId: 'cr-1');

    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );
  });

  test(
    "ne demande que les visites acceptées, à venir et non annulées de la personne",
    () async {
      final (r, fake) = await repo([(200, <Object?>[])]);

      final res = await r.upcomingVisits(careRecipientId: 'cr-1');

      expect(res.isOk, isTrue);
      final q = fake.requests.last.url.queryParameters;
      expect(fake.requests.last.url.path, endsWith('/registrations'));
      expect(q['care_recipient_id'], 'eq.cr-1');
      expect(q['status'], 'eq.acceptee');
      expect(q['activities.type'], 'eq.visite');
      expect(q['activities.cancelled_at'], 'is.null');
      expect(
      q['activities.ends_at'],
      'gte.${now.toUtc().toIso8601String()}',
    );
      expect(q['select'], contains('activities!inner('));
    },
  );

  test(
    'trie par début, ne garde que les trois plus proches et accepte un lieu absent',
    () async {
      final (r, _) = await repo([
        (
          200,
          [
            _row('d', 'Visite de Dora', '2026-12-20T14:00:00+00:00'),
            _row(
              'b',
              'Visite de Bob',
              '2026-12-08T14:00:00+00:00',
              location: null,
            ),
            _row(
              'c',
              'Visite de Cléo',
              '2026-12-12T14:00:00+00:00',
              location: 'Salon',
            ),
            _row('a', 'Visite de Ada', '2026-12-07T09:30:00+00:00'),
          ],
        ),
      ]);

      final res = await r.upcomingVisits(careRecipientId: 'cr-1');

      final visits = res.when(ok: (v) => v, err: (_) => []);
      expect(visits.map((v) => v.registrationId), ['a', 'b', 'c']);
      expect(visits.first.title, 'Visite de Ada');
      expect(
        visits.first.startsAt,
        DateTime.parse('2026-12-07T09:30:00+00:00').toLocal(),
      );
      expect(visits[1].location, '');
      expect(visits[2].location, 'Salon');
    },
  );

  test("un échec du réseau devient une phrase au vouvoiement", () async {
    final (r, _) = await repo([
      (500, {'message': 'boom'}),
    ]);

    final res = await r.upcomingVisits(careRecipientId: 'cr-1');

    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      "Vos visites n'ont pas pu se charger. Réessayez.",
    );
  });
}
