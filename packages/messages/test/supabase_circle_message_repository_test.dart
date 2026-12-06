import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_messages/src/data/repositories/supabase_circle_message_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux serveur HTTP : rend les réponses prévues et garde les requêtes reçues.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final requests = <(String, String, String)>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = utf8.decode(await request.finalize().toBytes());
    requests.add((request.method, request.url.path, body));
    final (status, payload) = responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(payload == null ? '' : jsonEncode(payload))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

(SupabaseCircleMessageRepository, _FakeHttp) _repository(List<(int, Object?)> responses) {
  final http = _FakeHttp(responses);
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: http,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  return (SupabaseCircleMessageRepository(client, currentUserId: () => 'antoine'), http);
}

AppError _error<T>(Result<T> r) =>
    r.when(ok: (_) => fail('Une erreur était attendue'), err: (e) => e);

Map<String, Object?> _row(
  String id,
  String author, {
  String? display,
  String? full,
  bool caregiversOnly = false,
}) => {
  'id': id,
  'care_recipient_id': 'cr-1',
  'author_id': author,
  'author_display_name': display,
  'author_full_name': full,
  'author_photo_path': '$author/photo.jpg',
  'body': 'Texte $id',
  'caregivers_only': caregiversOnly,
  'created_at': '2026-12-06T10:02:00Z',
};

void main() {
  group('listMessages', () {
    test('lit le fil par list_circle_messages et nomme chaque auteur', () async {
      final (repo, http) = _repository([
        (
          200,
          [_row('m2', 'antoine', display: 'Antoine'), _row('m1', 'maxime', full: 'Maxime Martin')],
        ),
      ]);

      final messages = (await repo.listMessages(
        careRecipientId: 'cr-1',
      )).when(ok: (m) => m, err: (e) => fail(e.message));

      expect(http.requests.single.$2, '/rest/v1/rpc/list_circle_messages');
      expect(jsonDecode(http.requests.single.$3), {'p_care_recipient_id': 'cr-1'});
      expect(messages.map((m) => m.authorName), ['Antoine', 'Maxime']);
      expect(messages.map((m) => m.isMine), [true, false]);
      expect(messages.last.authorPhotoPath, 'maxime/photo.jpg');
      expect(messages.last.createdAt, DateTime.utc(2026, 12, 6, 10, 2));
    });

    test('rend le drapeau des messages entre aidants', () async {
      final (repo, _) = _repository([
        (
          200,
          [_row('m2', 'antoine', display: 'Antoine', caregiversOnly: true), _row('m1', 'kate')],
        ),
      ]);

      final messages = (await repo.listMessages(
        careRecipientId: 'cr-1',
      )).when(ok: (m) => m, err: (e) => fail(e.message));

      expect(messages.map((m) => m.caregiversOnly), [true, false]);
    });
  });

  group('sendMessage', () {
    test('insère seulement la personne aidée et le texte : la base pose l\'auteur', () async {
      final (repo, http) = _repository([(201, null)]);

      final result = await repo.sendMessage(careRecipientId: 'cr-1', body: 'Bonjour');

      expect(result.isOk, isTrue);
      expect(http.requests.single.$1, 'POST');
      expect(http.requests.single.$2, '/rest/v1/circle_messages');
      expect(jsonDecode(http.requests.single.$3), {'care_recipient_id': 'cr-1', 'body': 'Bonjour'});
    });

    test('un message entre aidants porte caregivers_only', () async {
      final (repo, http) = _repository([(201, null)]);

      final result = await repo.sendMessage(
        careRecipientId: 'cr-1',
        body: 'On en parle ce soir ?',
        caregiversOnly: true,
      );

      expect(result.isOk, isTrue);
      expect(jsonDecode(http.requests.single.$3), {
        'care_recipient_id': 'cr-1',
        'body': 'On en parle ce soir ?',
        'caregivers_only': true,
      });
    });

    test('un refus de la RLS devient forbidden', () async {
      final (repo, _) = _repository([
        (403, {'code': '42501', 'message': 'new row violates row-level security policy'}),
      ]);

      final error = _error(await repo.sendMessage(careRecipientId: 'cr-1', body: 'Bonjour'));

      expect(error.code, AppErrorCode.forbidden);
      expect(error.message, 'Tu ne peux pas écrire au cercle de cette personne.');
    });

    test('un texte refusé par la base devient validation', () async {
      final (repo, _) = _repository([
        (
          400,
          {
            'code': '23514',
            'message': 'violates check constraint circle_messages_body_length_check',
          },
        ),
      ]);

      final error = _error(await repo.sendMessage(careRecipientId: 'cr-1', body: 'x'));

      expect(error.code, AppErrorCode.validation);
      expect(error.message, isNot(contains('circle_messages')));
    });
  });
}
