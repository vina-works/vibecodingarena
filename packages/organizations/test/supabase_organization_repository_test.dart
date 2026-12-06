import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_organizations/vca_organizations.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final requests = <({String method, Uri url, String body})>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add((
      method: request.method,
      url: request.url,
      body: await request.finalize().bytesToString(),
    ));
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

Map<String, Object?> _orgRow({String type = 'ehpad'}) => {
      'id': 'org-1',
      'name': 'Les Tilleuls',
      'type': type,
      'address': '8 rue du Parc, Lyon',
      'created_at': '2026-12-05T10:00:00+00:00',
    };

void main() {
  Future<SupabaseClient> signedInClient(List<(int, Object?)> responses) async {
    final httpClient = _FakeHttp([(200, _sessionPayload), ...responses]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
    return client;
  }

  test('refuse getMyOrganization et saveMyOrganization sans session', () async {
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    final useCases = composeOrganizations(client);

    final getRes = await useCases.getMyOrganization();
    expect(
      getRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );

    final saveRes = await useCases.saveMyOrganization(
      name: 'Les Tilleuls',
      type: OrganizationType.ehpad,
      address: '8 rue du Parc, Lyon',
    );
    expect(
      saveRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );
  });

  test('getMyOrganization retourne null sans rattachement ou structure introuvable',
      () async {
    final c1 = await signedInClient([(200, null)]);
    final res1 = await composeOrganizations(c1).getMyOrganization();
    expect(res1.when(ok: (o) => o, err: (_) => 'err'), isNull);

    final c2 = await signedInClient([
      (200, {'organization_id': 'org-1'}),
      (200, null),
    ]);
    final res2 = await composeOrganizations(c2).getMyOrganization();
    expect(res2.when(ok: (o) => o, err: (_) => 'err'), isNull);
  });

  test('getMyOrganization lit la structure rattachée', () async {
    final client = await signedInClient([
      (200, {'organization_id': 'org-1'}),
      (200, _orgRow(type: 'ccas')),
    ]);
    final res = await composeOrganizations(client).getMyOrganization();
    final org = res.when(ok: (o) => o, err: (_) => null);
    expect(org?.id, 'org-1');
    expect(org?.name, 'Les Tilleuls');
    expect(org?.type, OrganizationType.ccas);
  });

  test('saveMyOrganization crée via RPC quand aucune structure existe', () async {
    final client = await signedInClient([
      (200, null),
      (200, 'org-1'),
      (200, _orgRow(type: 'mairie')),
    ]);
    final res = await composeOrganizations(client).saveMyOrganization(
      name: 'Les Tilleuls',
      type: OrganizationType.mairie,
      address: '8 rue du Parc, Lyon',
    );
    final org = res.when(ok: (o) => o, err: (_) => null);
    expect(org?.type, OrganizationType.mairie);
  });

  test('saveMyOrganization met à jour la structure existante', () async {
    final client = await signedInClient([
      (200, {'organization_id': 'org-1'}),
      (200, _orgRow(type: 'ehpad')),
    ]);
    final res = await composeOrganizations(client).saveMyOrganization(
      name: 'Les Tilleuls',
      type: OrganizationType.ehpad,
      address: '8 rue du Parc, Lyon',
    );
    final org = res.when(ok: (o) => o, err: (_) => null);
    expect(org?.type, OrganizationType.ehpad);
  });

  test('traduit les erreurs Postgrest 42501 et autres en AppError', () async {
    final cForbidden = await signedInClient([
      (200, {'organization_id': 'org-1'}),
      (
        400,
        {'code': '42501', 'message': 'denied', 'details': null, 'hint': null},
      ),
    ]);
    final r1 = await composeOrganizations(cForbidden).saveMyOrganization(
      name: 'Les Tilleuls',
      type: OrganizationType.ehpad,
      address: '8 rue du Parc, Lyon',
    );
    expect(
      r1.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.forbidden,
    );

    final cOther = await signedInClient([
      (200, {'organization_id': 'org-1'}),
      (
        400,
        {'code': '22000', 'message': 'bad', 'details': null, 'hint': null},
      ),
    ]);
    final r2 = await composeOrganizations(cOther).saveMyOrganization(
      name: 'Les Tilleuls',
      type: OrganizationType.ehpad,
      address: '8 rue du Parc, Lyon',
    );
    expect(
      r2.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );

    final cUnknownType = await signedInClient([
      (200, {'organization_id': 'org-1'}),
      (200, _orgRow(type: 'inconnu')),
    ]);
    final r3 = await composeOrganizations(cUnknownType).getMyOrganization();
    expect(
      r3.when(ok: (o) => o?.type, err: (_) => null),
      OrganizationType.association,
    );
  });

  test('listOrganizationStaff exige une session et lit les membres', () async {
    final unauthClient = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(unauthClient.dispose);
    final unauthRes =
        await composeOrganizations(unauthClient).listOrganizationStaff();
    expect(
      unauthRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );

    final client = await signedInClient([
      (
        200,
        [
          {
            'profile_id': 'u-1',
            'display_name': 'Alice',
            'email': 'alice@mairie.fr',
            'created_at': '2026-12-05T10:00:00+00:00',
          },
        ],
      ),
      (200, {'unexpected': true}),
    ]);
    final useCases = composeOrganizations(client);

    final listRes = await useCases.listOrganizationStaff();
    final members =
        listRes.when(ok: (m) => m, err: (_) => const <OrganizationMember>[]);
    expect(members.length, 1);
    expect(members.single.label, 'Alice');

    final fallbackRes = await useCases.listOrganizationStaff();
    expect(fallbackRes.when(ok: (m) => m, err: (_) => null), isEmpty);
  });

  test('listOrganizationStaff signe photo_path si présent et retombe sur null', () async {
    final client = await signedInClient([
      (
        200,
        [
          {
            'profile_id': 'u-1',
            'display_name': 'Alice',
            'email': 'alice@mairie.fr',
            'photo_path': 'u-1/photo.jpg',
            'created_at': '2026-12-05T10:00:00+00:00',
          },
          {
            'profile_id': 'u-2',
            'display_name': 'Bob',
            'email': 'bob@mairie.fr',
            'photo_path': 'u-2/photo.jpg',
            'created_at': '2026-12-05T10:00:00+00:00',
          },
        ],
      ),
      (200, {'signedURL': '/object/sign/profile-photos/u-1/photo.jpg?token=abc'}),
      (403, {'error': 'forbidden'}),
    ]);

    final res = await composeOrganizations(client).listOrganizationStaff();
    final members = res.when(ok: (m) => m, err: (e) => throw StateError('$e'));
    expect(members[0].photoPath, 'u-1/photo.jpg');
    expect(members[0].photoUrl, contains('/object/sign/profile-photos/u-1/photo.jpg?token=abc'));
    expect(members[1].photoPath, 'u-2/photo.jpg');
    expect(members[1].photoUrl, isNull);
  });

  test('addOrganizationStaff exige une session, mappe réponse et erreurs RPC',
      () async {
    final unauthClient = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(unauthClient.dispose);
    final unauthRes = await composeOrganizations(unauthClient)
        .addOrganizationStaff(email: 'carol@mairie.fr');
    expect(
      unauthRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );

    final memberRow = {
      'profile_id': 'u-2',
      'display_name': null,
      'email': 'carol@mairie.fr',
      'created_at': '2026-12-05T11:00:00+00:00',
    };
    final client = await signedInClient([
      (200, [memberRow]),
      (200, memberRow),
      (200, const <Object>[]),
      (400, {'code': 'P0002', 'message': 'account not found', 'details': null, 'hint': null}),
      (400, {'code': '23505', 'message': 'already member', 'details': null, 'hint': null}),
      (400, {'code': '42501', 'message': 'already attached to an organization', 'details': null, 'hint': null}),
    ]);
    final useCases = composeOrganizations(client);

    final listRes = await useCases.addOrganizationStaff(email: 'carol@mairie.fr');
    expect(listRes.when(ok: (m) => m.label, err: (_) => null), 'carol@mairie.fr');

    final mapRes = await useCases.addOrganizationStaff(email: 'carol@mairie.fr');
    expect(mapRes.when(ok: (m) => m.profileId, err: (_) => null), 'u-2');

    final emptyRes =
        await useCases.addOrganizationStaff(email: 'carol@mairie.fr');
    expect(
      emptyRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );

    final p0002Res =
        await useCases.addOrganizationStaff(email: 'carol@mairie.fr');
    expect(
      p0002Res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );

    final dupRes = await useCases.addOrganizationStaff(email: 'carol@mairie.fr');
    expect(
      dupRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );

    final attachedRes =
        await useCases.addOrganizationStaff(email: 'carol@mairie.fr');
    expect(
      attachedRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.forbidden,
    );
  });

  test('removeOrganizationStaff exige une session, appelle la RPC et mappe 42501 / P0002',
      () async {
    final unauthClient = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(unauthClient.dispose);
    final unauthRes = await composeOrganizations(unauthClient)
        .removeOrganizationStaff(profileId: 'u-2');
    expect(
      unauthRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );

    final httpClient = _FakeHttp([
      (200, _sessionPayload),
      (200, null),
      (
        400,
        {
          'code': '42501',
          'message': 'only organization owner can remove staff',
          'details': null,
          'hint': null,
        },
      ),
      (
        400,
        {
          'code': 'P0002',
          'message': 'staff member not found',
          'details': null,
          'hint': null,
        },
      ),
    ]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
    final useCases = composeOrganizations(client);

    final okRes = await useCases.removeOrganizationStaff(profileId: 'u-2');
    expect(okRes.isOk, isTrue);
    expect(
      httpClient.requests.last.url.path,
      '/rest/v1/rpc/remove_organization_staff',
    );
    expect(
      jsonDecode(httpClient.requests.last.body),
      {'p_profile_id': 'u-2'},
    );

    final forbiddenRes =
        await useCases.removeOrganizationStaff(profileId: 'u-2');
    expect(
      forbiddenRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.forbidden,
    );

    final notFoundRes =
        await useCases.removeOrganizationStaff(profileId: 'u-3');
    expect(
      notFoundRes.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.notFound,
    );
  });
}
