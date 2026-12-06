import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final requestedUrls = <Uri>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestedUrls.add(request.url);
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
    'email': 'a@b.fr',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'created_at': '2026-12-05T00:00:00Z',
  },
};

void main() {
  Future<(SupabaseClient, _FakeHttp)> signedInClientWithHttp(
    List<(int, Object?)> responses,
  ) async {
    final fakeHttp = _FakeHttp([(200, _sessionPayload), ...responses]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: fakeHttp,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
    return (client, fakeHttp);
  }

  Future<SupabaseClient> signedInClient(List<(int, Object?)> responses) async {
    final (client, _) = await signedInClientWithHttp(responses);
    return client;
  }

  test('refuse listNotifications sans session', () async {
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    final res = await composeNotifications(client).listNotifications();
    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );
  });

  test('agrège les alertes famille et structure depuis Supabase', () async {
    final future =
        DateTime.now().toUtc().add(const Duration(hours: 10)).toIso8601String();
    final created =
        DateTime.now().toUtc().subtract(const Duration(hours: 1)).toIso8601String();

    final client = await signedInClient([
      // circle_members
      (
        200,
        [
          {'care_recipient_id': 'cr-1'},
        ],
      ),
      // care_recipients (created_by)
      (
        200,
        [
          {'id': 'cr-2'},
        ],
      ),
      // registrations
      (
        200,
        [
          {
            'id': 'reg-1',
            'status': 'acceptee',
            'task_id': 'task-1',
            'created_at': created,
            'care_recipients': {'full_name': 'Simone'},
            'activities': {
              'title': 'Chorale',
              'starts_at': future,
              'photos': ['https://example.test/p.jpg'],
            },
            'tasks': {'assigned_to': null, 'status': 'a_faire'},
          },
        ],
      ),
      // organization_staff
      (200, {'organization_id': 'org-1'}),
      // activities
      (
        200,
        [
          {
            'id': 'act-1',
            'title': 'Loto',
            'starts_at': future,
            'capacity': 10,
            'registrations': [
              {'status': 'acceptee'},
              {'status': 'refusee'},
            ],
          },
        ],
      ),
    ]);

    final res = await composeNotifications(client).listNotifications();
    final list = res.when(ok: (items) => items, err: (_) => <AppNotification>[]);
    expect(list.any((n) => n.id == 'escort-reg-1'), isTrue);
    expect(list.any((n) => n.id == 'photos-reg-1'), isTrue);
    expect(list.any((n) => n.id == 'org-reg-act-1'), isTrue);
  });

  test('traduit les erreurs Postgrest en AppError.unexpected', () async {
    final client = await signedInClient([
      (
        400,
        {'code': '42000', 'message': 'boom', 'details': null, 'hint': null},
      ),
    ]);

    final res = await composeNotifications(client).listNotifications();
    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );
  });

  test('la requête circle_members ne lit que les adhésions acceptées', () async {
    final (client, fakeHttp) = await signedInClientWithHttp([
      // circle_members
      (200, <Map<String, dynamic>>[]),
      // care_recipients (created_by)
      (200, <Map<String, dynamic>>[]),
      // organization_staff
      (200, null),
    ]);

    await composeNotifications(client).listNotifications();

    final circleMembersUrl = fakeHttp.requestedUrls.firstWhere(
      (u) => u.path.endsWith('/circle_members'),
    );
    expect(circleMembersUrl.queryParameters['joined_at'], 'not.is.null');
  });

  test('une visite acceptée ne devient pas une activité sans accompagnateur', () async {
    final future =
        DateTime.now().toUtc().add(const Duration(hours: 10)).toIso8601String();
    final created =
        DateTime.now().toUtc().subtract(const Duration(hours: 1)).toIso8601String();

    final client = await signedInClient([
      (200, [{'care_recipient_id': 'cr-1'}]),
      (200, <Map<String, dynamic>>[]),
      // registrations : une visite acceptée, sans tâche d'accompagnement
      (
        200,
        [
          {
            'id': 'reg-visite',
            'status': 'acceptee',
            'task_id': null,
            'created_at': created,
            'care_recipients': {'full_name': 'Simone'},
            'activities': {
              'title': 'Visite de Bob',
              'starts_at': future,
              'photos': <String>[],
              'type': 'visite',
            },
            'tasks': null,
          },
        ],
      ),
      (200, null),
    ]);

    final res = await composeNotifications(client).listNotifications();
    final list = res.when(ok: (items) => items, err: (_) => <AppNotification>[]);
    expect(list.where((n) => n.id.endsWith('reg-visite')), isEmpty);
  });

  test('alerte de remplissage : seules les activités ordinaires de la structure sont lues', () async {
    final (client, fakeHttp) = await signedInClientWithHttp([
      (200, <Map<String, dynamic>>[]),
      (200, <Map<String, dynamic>>[]),
      (200, {'organization_id': 'org-1'}),
      (200, <Map<String, dynamic>>[]),
    ]);

    await composeNotifications(client).listNotifications();

    final url = fakeHttp.requestedUrls.firstWhere((u) => u.path.endsWith('/activities'));
    expect(url.queryParameters['type'], 'eq.activite');
  });
}
