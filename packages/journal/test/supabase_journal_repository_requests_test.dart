import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_journal/src/data/repositories/supabase_elder_journal_repository.dart';
import 'package:vca_journal/src/data/repositories/supabase_journal_repository.dart';
import 'package:vca_shared/vca_shared.dart';

// Un faux client HTTP : on vérifie ce que les repositories demandent à la base,
// sans réseau. Une nouvelle n'a plus de colonne `title` : la demander ferait
// échouer la requête une fois la migration appliquée.
class _RecordingHttp extends http.BaseClient {
  _RecordingHttp(this.responses);

  final List<(int, Object?)> responses;
  final List<http.BaseRequest> requests = [];
  final List<String> bodies = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    bodies.add(await request.finalize().bytesToString());
    requests.add(request);
    final (status, body) = responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

const _row = {
  'id': 'j-1',
  'care_recipient_id': 'proche-1',
  'content': 'Promenade au jardin.',
  'mood': null,
  'meal': null,
  'entry_date': '2026-12-06',
  'created_at': '2026-12-06T10:00:00+00:00',
};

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

SupabaseClient _client(_RecordingHttp httpClient) {
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: httpClient,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  return client;
}

void main() {
  test('la liste du journal ne demande pas de colonne title', () async {
    final fake = _RecordingHttp([
      (200, [_row]),
    ]);
    final result = await SupabaseJournalRepository(
      _client(fake),
    ).listJournalEntries(careRecipientId: 'proche-1');

    expect(result.when(ok: (e) => e.length, err: (_) => -1), 1);
    final columns = fake.requests.single.url.queryParameters['select']!;
    expect(columns, isNot(contains('title')));
    expect(columns, contains('content'));
  });

  test('les nouvelles de l\'aîné ne demandent pas de colonne title', () async {
    final fake = _RecordingHttp([
      (200, {'ehpad_id': 'ehpad-1'}),
      (200, {'name': 'EHPAD des Tilleuls'}),
      (200, [_row]),
    ]);
    final result = await SupabaseElderJournalRepository(
      _client(fake),
    ).loadElderJournal(careRecipientId: 'proche-1');

    expect(result.when(ok: (j) => j.entries.length, err: (_) => -1), 1);
    expect(fake.requests, hasLength(3));
    expect(
      fake.requests.last.url.queryParameters['select'],
      isNot(contains('title')),
    );
  });

  // Ces phrases sont lues par la personne aidée : elles se disent à « vous ».
  test(
    'les nouvelles de l\'aîné sans fiche visible : phrase au vouvoiement',
    () async {
      // La RLS cache la fiche : la base ne rend aucune ligne.
      final fake = _RecordingHttp([(200, null)]);
      final result = await SupabaseElderJournalRepository(
        _client(fake),
      ).loadElderJournal(careRecipientId: 'proche-1');

      result.when(
        ok: (_) => fail('une erreur était attendue'),
        err: (error) {
          expect(error.code, AppErrorCode.forbidden);
          expect(
            error.message,
            "Vous n'avez pas accès aux nouvelles de cet établissement.",
          );
        },
      );
    },
  );

  test(
    'les nouvelles de l\'aîné qui ne chargent pas : phrase au vouvoiement',
    () async {
      final fake = _RecordingHttp([
        (500, {'code': 'XX000', 'message': 'boom'}),
      ]);
      final result = await SupabaseElderJournalRepository(
        _client(fake),
      ).loadElderJournal(careRecipientId: 'proche-1');

      result.when(
        ok: (_) => fail('une erreur était attendue'),
        err: (error) {
          expect(error.code, AppErrorCode.unexpected);
          expect(
            error.message,
            "Les nouvelles n'ont pas pu se charger. Réessayez.",
          );
        },
      );
    },
  );

  test('publier une nouvelle n\'envoie ni ne relit de colonne title', () async {
    final fake = _RecordingHttp([(200, _sessionPayload), (201, _row)]);
    final client = _client(fake);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');

    final result = await SupabaseJournalRepository(client).createJournalEntry(
      ehpadId: 'ehpad-1',
      careRecipientId: 'proche-1',
      content: 'Promenade au jardin.',
      entryDate: DateTime(2026, 12, 6),
    );

    expect(result.when(ok: (e) => e.id, err: (_) => 'err'), 'j-1');
    final insert = fake.requests.last;
    expect(insert.url.queryParameters['select'], isNot(contains('title')));
    expect(
      jsonDecode(fake.bodies.last) as Map<String, dynamic>,
      isNot(contains('title')),
    );
  });

  test('listEhpadResidents lit photo_path, signe l URL et retombe sur null en erreur',
      () async {
    final fake = _RecordingHttp([
      (
        200,
        [
          {'id': 'cr-1', 'full_name': 'Robert', 'photo_path': 'cr-1/photo.jpg'},
          {'id': 'cr-2', 'full_name': 'Simone', 'photo_path': 'cr-2/photo.jpg'},
          {'id': 'cr-3', 'full_name': 'Jean', 'photo_path': null},
        ],
      ),
      (200, {'signedURL': '/object/sign/profile-photos/cr-1/photo.jpg?token=abc'}),
      (400, {'error': 'not found'}),
    ]);
    final res = await SupabaseJournalRepository(_client(fake))
        .listEhpadResidents(ehpadId: 'ehpad-1');

    final residents = res.when(ok: (l) => l, err: (_) => throw StateError(''));
    expect(
      fake.requests.first.url.queryParameters['select'],
      contains('photo_path'),
    );
    expect(residents[0].photoPath, 'cr-1/photo.jpg');
    expect(residents[0].photoUrl, contains('/object/sign/profile-photos/cr-1/photo.jpg?token=abc'));
    expect(residents[1].photoPath, 'cr-2/photo.jpg');
    expect(residents[1].photoUrl, isNull);
    expect(residents[2].photoPath, isNull);
    expect(residents[2].photoUrl, isNull);
  });
}
