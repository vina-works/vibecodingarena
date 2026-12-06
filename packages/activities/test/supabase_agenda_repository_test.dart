import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_agenda_repository.dart';
import 'package:vca_activities/vca_activities.dart';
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

const _sessionPayload = {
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
  String startsAt, {
  String type = 'activite',
  String title = 'Atelier poterie',
  String? location = 'Salle des fêtes',
}) => {
  'id': id,
  'activities': {
    'title': title,
    'starts_at': startsAt,
    'ends_at': '2026-12-20T20:00:00+00:00',
    'location': location,
    'type': type,
  },
};

void main() {
  Future<(SupabaseClient, _FakeHttp)> signedIn(
    List<(int, Object?)> responses,
  ) async {
    final httpClient = _FakeHttp([(200, _sessionPayload), ...responses]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
    return (client, httpClient);
  }

  AppError? errorOf(Result<List<AgendaEntry>> r) =>
      r.when(ok: (_) => null, err: (e) => e);

  test('sans session : AppErrorCode.unauthenticated', () async {
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    final res = await composeListTodayAgenda(client)(careRecipientId: 'cr-1');

    expect(errorOf(res)?.code, AppErrorCode.unauthenticated);
  });

  test(
    'lit les inscriptions acceptées de la fiche, non annulées, sans filtre sur le type',
    () async {
      final (client, http) = await signedIn([(200, <Object?>[])]);

      final res = await SupabaseAgendaRepository(client).acceptedEntries(
        careRecipientId: 'cr-1',
        endsAfter: DateTime.utc(2026, 12, 6, 9),
      );

      expect(res.isOk, isTrue);
      final query = http.requests.last.url.queryParameters;
      expect(query['care_recipient_id'], 'eq.cr-1');
      expect(query['status'], 'eq.acceptee');
      expect(query['activities.cancelled_at'], 'is.null');
      expect(
        query['activities.ends_at'],
        startsWith('gte.2026-12-06T09:00:00'),
      );
      expect(query.containsKey('activities.type'), isFalse);
      expect(query['select'], contains('activities!inner'));
    },
  );

  test(
    'une visite sans lieu et une activité sont mappées et triées par début',
    () async {
      final (client, _) = await signedIn([
        (
          200,
          [
            _row('reg-2', '2026-12-12T14:00:00+00:00'),
            _row(
              'reg-1',
              '2026-12-08T15:00:00+00:00',
              type: 'visite',
              title: 'Visite de Marie',
              location: null,
            ),
          ],
        ),
      ]);

      final res = await SupabaseAgendaRepository(
        client,
      ).acceptedEntries(careRecipientId: 'cr-1');

      final entries = res.when(ok: (e) => e, err: (_) => <AgendaEntry>[]);
      expect(entries.map((e) => e.registrationId), ['reg-1', 'reg-2']);
      expect(entries.first.isVisit, isTrue);
      expect(entries.first.location, isNull);
      expect(entries.first.title, 'Visite de Marie');
      expect(entries.last.isVisit, isFalse);
      expect(entries.last.location, 'Salle des fêtes');
    },
  );

  test('la journée envoie les deux bornes à la base', () async {
    final (client, http) = await signedIn([(200, <Object?>[])]);

    await composeListTodayAgenda(client)(careRecipientId: 'cr-1');

    final query = http.requests.last.url.queryParameters;
    // Le jour civil local : minuit à minuit, converti en UTC pour la base.
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final dayEnd = DateTime(now.year, now.month, now.day + 1);
    expect(query['activities.ends_at'], 'gte.${dayStart.toUtc().toIso8601String()}');
    expect(query['activities.starts_at'], 'lt.${dayEnd.toUtc().toIso8601String()}');
  });

  test('une erreur de la base devient une phrase, jamais une trace', () async {
    final (client, _) = await signedIn([
      (500, {'message': 'boom'}),
    ]);

    final res = await composeListTodayAgenda(client)(careRecipientId: 'cr-1');

    expect(errorOf(res)?.code, AppErrorCode.unexpected);
    expect(
      errorOf(res)?.message,
      "Votre agenda n'a pas pu se charger. Réessayez.",
    );
  });
}
