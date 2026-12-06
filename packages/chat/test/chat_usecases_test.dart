import 'package:flutter_test/flutter_test.dart';
import 'package:vca_chat/src/data/repositories/supabase_chat_repository.dart';
import 'package:vca_chat/src/domain/usecases/list_messages.dart';
import 'package:vca_chat/src/domain/usecases/send_message.dart';
import 'package:vca_chat/vca_chat.dart';
import 'package:vca_shared/vca_shared.dart';

class FakeChatRepository implements ChatRepository {
  FakeChatRepository([List<CircleMessage>? initial]) : stored = [...?initial];

  final List<CircleMessage> stored;
  AppError? failWith;
  final sentBodies = <String>[];

  @override
  Future<Result<List<CircleMessage>>> listMessages({required String careRecipientId}) async {
    if (failWith != null) return Result.err(failWith!);
    return Result.ok([for (final m in stored) if (m.careRecipientId == careRecipientId) m]);
  }

  @override
  Future<Result<CircleMessage>> sendMessage({
    required String careRecipientId,
    required String body,
  }) async {
    if (failWith != null) return Result.err(failWith!);
    sentBodies.add(body);
    final message = CircleMessage(
      id: 'm${stored.length + 1}',
      careRecipientId: careRecipientId,
      authorId: 'moi',
      authorName: 'Mia',
      body: body,
      createdAt: DateTime.utc(2026, 12, 7, 10, 41),
    );
    stored.add(message);
    return Result.ok(message);
  }
}

CircleMessage message(String id, String body, {String careRecipientId = 'rose'}) => CircleMessage(
      id: id,
      careRecipientId: careRecipientId,
      authorId: 'paul',
      authorName: 'Paul',
      body: body,
      createdAt: DateTime(2026, 12, 7, 9),
    );

AppError? errorOf<T>(Result<T> result) => switch (result) {
      Err<T>(:final error) => error,
      Ok<T>() => null,
    };

void main() {
  group('SendMessage', () {
    test('envoie le texte sans les espaces autour', () async {
      final repository = FakeChatRepository();
      final send = makeSendMessage(repository: repository);

      final res = await send(careRecipientId: 'rose', body: '  Super.  ');

      expect(res, isA<Ok<CircleMessage>>());
      expect(repository.sentBodies, ['Super.']);
    });

    test('refuse un message vide ou fait d\'espaces avec une phrase claire', () async {
      final repository = FakeChatRepository();
      final send = makeSendMessage(repository: repository);

      for (final body in ['', '   ', '\n\t']) {
        final error = errorOf(await send(careRecipientId: 'rose', body: body));
        expect(error?.code, AppErrorCode.validation);
        expect(error?.message, 'Écris un message avant de l\'envoyer.');
      }
      expect(repository.sentBodies, isEmpty);
    });

    test('refuse un message trop long, accepte la limite exacte', () async {
      final repository = FakeChatRepository();
      final send = makeSendMessage(repository: repository);

      final tooLong = await send(careRecipientId: 'rose', body: 'a' * (maxMessageLength + 1));
      expect(errorOf(tooLong)?.code, AppErrorCode.validation);
      expect(repository.sentBodies, isEmpty);

      final atLimit = await send(careRecipientId: 'rose', body: 'a' * maxMessageLength);
      expect(atLimit, isA<Ok<CircleMessage>>());
    });

    test('rend l\'erreur du repository', () async {
      final repository = FakeChatRepository()
        ..failWith = const AppError(AppErrorCode.forbidden, 'Le fil est réservé aux membres du cercle.');
      final send = makeSendMessage(repository: repository);

      final res = await send(careRecipientId: 'rose', body: 'Coucou');

      expect(errorOf(res)?.code, AppErrorCode.forbidden);
    });
  });

  group('ListMessages', () {
    test('ne rend que le fil de la personne aidée demandée', () async {
      final repository = FakeChatRepository([
        message('1', 'Il a planté les tulipes.'),
        message('2', 'Autre cercle', careRecipientId: 'jean'),
      ]);
      final list = makeListMessages(repository: repository);

      final res = await list(careRecipientId: 'rose');

      expect(switch (res) { Ok(:final value) => value.map((m) => m.id).toList(), Err() => null }, ['1']);
    });
  });

  group('circleMessageFromRow', () {
    final base = {
      'id': 'm1',
      'care_recipient_id': 'rose',
      'author_id': 'paul',
      'body': 'Bonjour',
      'created_at': '2026-12-07T09:00:00+00:00',
    };

    test('prend le display_name de l\'auteur', () {
      final m = circleMessageFromRow({
        ...base,
        'author': {'display_name': 'Paul', 'full_name': 'Paul Martin'},
      });
      expect(m.authorName, 'Paul');
      expect(m.createdAt, DateTime.utc(2026, 12, 7, 9));
    });

    test('retombe sur full_name, puis sur un nom vide', () {
      expect(
        circleMessageFromRow({
          ...base,
          'author': {'display_name': ' ', 'full_name': 'Paul Martin'},
        }).authorName,
        'Paul Martin',
      );
      expect(circleMessageFromRow({...base, 'author': null}).authorName, '');
    });
  });
}
