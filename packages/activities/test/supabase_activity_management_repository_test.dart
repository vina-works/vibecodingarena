import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_activity_repository.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final requestedUrls = <Uri>[];
  final requestedBodies = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestedUrls.add(request.url);
    requestedBodies.add(await request.finalize().bytesToString());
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

Map<String, Object?> _activityRow({List<String> photos = const []}) => {
      'id': 'act-1',
      'organization_id': 'org-1',
      'title': 'Atelier chant',
      'description': 'Chorale',
      'starts_at': '2026-12-10T14:00:00+00:00',
      'ends_at': '2026-12-10T16:00:00+00:00',
      'location': 'Salle des fêtes',
      'capacity': 15,
      'theme': 'Chant',
      'photos': photos,
      'created_at': '2026-12-05T10:00:00+00:00',
      'organizations': {'name': 'Club des Lilas', 'type': 'association'},
      'registrations': [
        {'status': 'acceptee'},
        {'status': 'refusee'},
      ],
    };

Map<String, Object?> _regRow({String status = 'proposee'}) => {
      'id': 'reg-1',
      'activity_id': 'act-1',
      'care_recipient_id': 'cr-1',
      'registered_by': 'user-1',
      'task_id': null,
      'status': status,
      'created_at': '2026-12-05T11:00:00+00:00',
      'care_recipients': {'full_name': 'Simone'},
      'activities': {
        'title': 'Atelier chant',
        'starts_at': '2026-12-10T14:00:00+00:00',
        'ends_at': '2026-12-10T16:00:00+00:00',
        'location': 'Salle des fêtes',
        'photos': ['https://example.test/p.jpg'],
      },
    };

void main() {
  test('lit une activité importée : places vides, structure office de tourisme', () async {
    final row = _activityRow()
      ..['capacity'] = null
      ..['organizations'] = {'name': 'Office de tourisme du Val', 'type': 'office_tourisme'};
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([(200, _sessionPayload), (200, [row])]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');

    final res = await composeActivities(client).listCatalog();
    final activity = res.when(ok: (l) => l.single, err: (e) => throw StateError('$e'));
    expect(activity.capacity, isNull);
    expect(activity.remainingSeats, isNull);
    expect(activity.organizationTypeLabel, 'Office de tourisme');
  });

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

  test('refuse les actions sans session', () async {
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    final res = await composeActivities(client).listCatalog();
    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );
  });

  test('liste le catalogue avec filtre et gère les activités structure',
      () async {
    final c1 = await signedInClient([
      (200, [_activityRow()]),
      (200, [_activityRow()]),
      (200, _activityRow()),
      (200, null),
    ]);
    final uc = composeActivities(c1);

    final cat = await uc.listCatalog(search: 'lilas', theme: 'Chant');
    expect(cat.when(ok: (l) => l.length, err: (_) => 0), 1);

    final orgList = await uc.listByOrganization('org-1');
    expect(orgList.when(ok: (l) => l.single.registeredCount, err: (_) => 0), 1);

    final created = await uc.createActivity(
      organizationId: 'org-1',
      title: 'Atelier chant',
      description: 'Chorale',
      startsAt: DateTime.utc(2026, 12, 10, 14),
      endsAt: DateTime.utc(2026, 12, 10, 16),
      location: 'Salle des fêtes',
      capacity: 15,
      theme: 'Chant',
    );
    expect(created.isOk, isTrue);

    final del = await uc.deleteActivity('act-1');
    expect(del.isOk, isTrue);
  });

  test('gère photos, inscriptions, proches et réponses aux propositions',
      () async {
    final c1 = await signedInClient([
      (200, {'photos': <String>[]}),
      (200, _activityRow(photos: ['https://example.test/a.jpg'])),
      (200, [_regRow()]),
      (
        200,
        [
          {'care_recipient_id': 'cr-1', 'full_name': 'Simone Dupuis'},
        ],
      ),
      (
        200,
        [
          {
            'care_recipients': {
              'id': 'cr-1',
              'full_name': 'Simone',
              'interests': ['Jeux'],
            },
          },
        ],
      ),
      (
        200,
        [
          {'id': 'cr-2', 'full_name': 'Marcel', 'interests': <String>[]},
        ],
      ),
      (200, {'id': 'cr-3', 'full_name': 'Jeanne', 'interests': <String>[]}),
      (200, null),
      (
        200,
        [
          {'care_recipient_id': 'cr-1'},
        ],
      ),
      (
        200,
        [
          {'id': 'cr-2'},
        ],
      ),
      (200, [_regRow()]),
      (200, _regRow()),
      (200, _regRow(status: 'acceptee')),
    ]);
    final uc = composeActivities(c1);

    final added = await uc.addActivityPhoto(
      activityId: 'act-1',
      photoUrl: 'https://example.test/a.jpg',
    );
    expect(added.when(ok: (a) => a.photos.length, err: (_) => 0), 1);

    final regs = await uc.listRegistrationsForActivity('act-1');
    expect(
      regs.when(ok: (r) => r.single.careRecipientName, err: (_) => ''),
      'Simone Dupuis',
    );

    final crs = await uc.listMyCareRecipients();
    expect(crs.when(ok: (l) => l.length, err: (_) => 0), 2);

    final quick = await uc.createQuickCareRecipient(fullName: 'Jeanne');
    expect(quick.when(ok: (c) => c.fullName, err: (_) => ''), 'Jeanne');

    final myRegs = await uc.listMyRegistrations();
    expect(myRegs.when(ok: (l) => l.length, err: (_) => 0), 1);

    final proposed = await uc.proposeActivity(
      activityId: 'act-1',
      careRecipientId: 'cr-1',
    );
    expect(proposed.isOk, isTrue);

    final accepted = await uc.respondToProposal(
      registration: proposed.when(ok: (r) => r, err: (_) => throw 'err'),
      accepted: true,
    );
    expect(
      accepted.when(ok: (r) => r.status, err: (_) => null),
      RegistrationStatus.acceptee,
    );
  });

  test('une inscription sans auteur se lit : registered_by null reste null',
      () async {
    final row = _regRow()..['registered_by'] = null;
    final client = await signedInClient([
      (200, [row]),
      (
        200,
        [
          {'care_recipient_id': 'cr-1', 'full_name': 'Simone'},
        ],
      ),
    ]);

    final res =
        await composeActivities(client).listRegistrationsForActivity('act-1');
    final reg = res.when(ok: (l) => l.single, err: (e) => throw StateError('$e'));

    expect(reg.registeredBy, isNull);
    expect(reg.careRecipientName, 'Simone');
  });

  test('traduit les erreurs 23505, 42501 et génériques', () async {
    final cConflict = await signedInClient([
      (
        409,
        {'code': '23505', 'message': 'dup', 'details': null, 'hint': null},
      ),
    ]);
    final r1 = await composeActivities(cConflict).proposeActivity(
      activityId: 'act-1',
      careRecipientId: 'cr-1',
    );
    expect(
      r1.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.conflict,
    );

    final cForbidden = await signedInClient([
      (
        400,
        {'code': '42501', 'message': 'denied', 'details': null, 'hint': null},
      ),
    ]);
    final r2 = await composeActivities(cForbidden).createActivity(
      organizationId: 'org-1',
      title: 'Atelier chant',
      description: '',
      startsAt: DateTime.utc(2026, 12, 10, 14),
      endsAt: DateTime.utc(2026, 12, 10, 16),
      location: 'Salle',
      capacity: 10,
      theme: 'Chant',
    );
    expect(
      r2.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.forbidden,
    );

    final cErr = await signedInClient([
      (
        400,
        {'code': '22000', 'message': 'bad', 'details': null, 'hint': null},
      ),
    ]);
    final r3 = await composeActivities(cErr).listCatalog();
    expect(
      r3.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );
  });

  test('listMyCareRecipients filtre les adhésions acceptées (joined_at not null)', () async {
    final (client, fakeHttp) = await signedInClientWithHttp([
      // circle_members
      (200, <Map<String, dynamic>>[]),
      // care_recipients (created_by)
      (200, <Map<String, dynamic>>[]),
    ]);

    await composeActivities(client).listMyCareRecipients();

    final circleMembersUrl = fakeHttp.requestedUrls.firstWhere(
      (u) => u.path.endsWith('/circle_members'),
    );
    expect(circleMembersUrl.queryParameters['joined_at'], 'not.is.null');
  });

  test('la lecture des identifiants de cercle filtre les adhésions acceptées', () async {
    final (client, fakeHttp) = await signedInClientWithHttp([
      // circle_members
      (200, <Map<String, dynamic>>[]),
      // care_recipients (created_by)
      (200, <Map<String, dynamic>>[]),
    ]);

    await composeActivities(client).listMyRegistrations();

    final circleMembersUrl = fakeHttp.requestedUrls.firstWhere(
      (u) => u.path.endsWith('/circle_members'),
    );
    expect(circleMembersUrl.queryParameters['joined_at'], 'not.is.null');
  });

  test('listRegistrationsForActivity accepte registered_by null (auteur supprimé)', () async {
    final row = _regRow()..['registered_by'] = null;
    final client = await signedInClient([
      (200, [row]),
      (
        200,
        [
          {'care_recipient_id': 'cr-1', 'full_name': 'Simone Dupuis'},
        ],
      ),
    ]);

    final res = await composeActivities(client).listRegistrationsForActivity('act-1');
    final record = res.when(ok: (l) => l.single, err: (e) => throw StateError('$e'));
    expect(record.registeredBy, isNull);
    expect(record.careRecipientName, 'Simone Dupuis');
  });

  test('lit tarif et liens importés et écrit capacity null sans toucher aux champs importés', () async {
    final rowPayant = _activityRow()
      ..['capacity'] = null
      ..['price_type'] = 'payant'
      ..['price_eur'] = 12.5
      ..['registration_url'] = 'https://mairie.test/inscrire'
      ..['source_url'] = 'https://mairie.test/agenda';
    final rowGratuit = _activityRow()..['price_type'] = 'gratuit';
    final rowAPreciser = _activityRow()..['price_type'] = 'a_preciser';

    final (client, fakeHttp) = await signedInClientWithHttp([
      (200, [rowPayant, rowGratuit, rowAPreciser]),
      (200, rowPayant),
      (200, rowPayant),
    ]);
    final uc = composeActivities(client);

    final listRes = await uc.listByOrganization('org-1');
    final items = listRes.when(ok: (l) => l, err: (e) => throw StateError('$e'));
    expect(items[0].priceType, 'payant');
    expect(items[0].priceEur, 12.5);
    expect(items[0].priceLabel, '12,50 €');
    expect(items[0].registrationUrl, 'https://mairie.test/inscrire');
    expect(items[0].sourceUrl, 'https://mairie.test/agenda');
    expect(items[1].priceLabel, 'Gratuit');
    expect(items[2].priceLabel, 'Tarif à préciser');

    final created = await uc.createActivity(
      organizationId: 'org-1',
      title: 'Atelier ouvert',
      description: '',
      startsAt: DateTime.utc(2026, 12, 10, 14),
      endsAt: DateTime.utc(2026, 12, 10, 16),
      location: 'Mairie',
      capacity: null,
      theme: 'Chant',
    );
    expect(created.isOk, isTrue);

    final updated = await uc.updateActivity(
      activityId: 'act-1',
      title: 'Atelier ouvert',
      description: '',
      startsAt: DateTime.utc(2026, 12, 10, 14),
      endsAt: DateTime.utc(2026, 12, 10, 16),
      location: 'Mairie',
      capacity: null,
      theme: 'Chant',
      stepFree: false,
      companionWelcome: true,
    );
    expect(updated.isOk, isTrue);

    final writeBodies = fakeHttp.requestedBodies.skip(2).toList();
    expect(writeBodies.length, 2);
    for (final raw in writeBodies) {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded.containsKey('capacity'), isTrue);
      expect(decoded['capacity'], isNull);
      expect(decoded.containsKey('price_type'), isFalse);
      expect(decoded.containsKey('price_eur'), isFalse);
      expect(decoded.containsKey('registration_url'), isFalse);
      expect(decoded.containsKey('source_url'), isFalse);
    }
  });

  test('listRegistrationsForActivity signe photo_path si renvoyé et retombe sur null', () async {
    final row1 = _regRow()..['id'] = 'reg-1'..['care_recipient_id'] = 'cr-1';
    final row2 = _regRow()..['id'] = 'reg-2'..['care_recipient_id'] = 'cr-2';
    final client = await signedInClient([
      (200, [row1, row2]),
      (
        200,
        [
          {
            'care_recipient_id': 'cr-1',
            'full_name': 'Robert',
            'photo_path': 'cr-1/photo.jpg',
          },
          {
            'care_recipient_id': 'cr-2',
            'full_name': 'Simone',
            'photo_path': 'cr-2/photo.jpg',
          },
        ],
      ),
      (200, {'signedURL': '/object/sign/profile-photos/cr-1/photo.jpg?token=abc'}),
      (403, {'error': 'forbidden'}),
    ]);

    final res = await composeActivities(client).listRegistrationsForActivity('act-1');
    final list = res.when(ok: (l) => l, err: (e) => throw StateError('$e'));
    expect(list[0].careRecipientPhotoUrl, contains('/object/sign/profile-photos/cr-1/photo.jpg?token=abc'));
    expect(list[1].careRecipientPhotoUrl, isNull);
  });

  test('le catalogue ne lit que les activités ordinaires, jamais une visite', () async {
    final (client, fakeHttp) = await signedInClientWithHttp([
      (200, <Map<String, dynamic>>[]),
    ]);

    await composeActivities(client).listCatalog();

    final url = fakeHttp.requestedUrls.firstWhere((u) => u.path.endsWith('/activities'));
    expect(url.queryParameters['type'], 'eq.activite');
  });

  test('la liste de la structure ne lit que ses activités ordinaires', () async {
    final (client, fakeHttp) = await signedInClientWithHttp([
      (200, <Map<String, dynamic>>[]),
    ]);

    await composeActivities(client).listByOrganization('org-1');

    final url = fakeHttp.requestedUrls.firstWhere((u) => u.path.endsWith('/activities'));
    expect(url.queryParameters['organization_id'], 'eq.org-1');
    expect(url.queryParameters['type'], 'eq.activite');
  });

  test('les listes de la famille ne lisent que les activités ordinaires', () async {
    final (client, fakeHttp) = await signedInClientWithHttp([
      (200, <Map<String, dynamic>>[]),
      (200, <Map<String, dynamic>>[]),
    ]);
    final repository = SupabaseActivityRepository(client);

    await repository.listUpcomingActivities(from: DateTime.utc(2026, 12, 6));
    await repository.listPastActivities(before: DateTime.utc(2026, 12, 6));

    final urls = fakeHttp.requestedUrls.where((u) => u.path.endsWith('/activities')).toList();
    expect(urls, hasLength(2));
    for (final url in urls) {
      expect(url.queryParameters['type'], 'eq.activite');
    }
  });
}
