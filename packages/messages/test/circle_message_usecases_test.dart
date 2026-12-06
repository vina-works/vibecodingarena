import 'package:flutter_test/flutter_test.dart';
import 'package:vca_messages/vca_messages.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : garde les appels pour les vérifier.
class _FakeRepository implements CircleMessageRepository {
  _FakeRepository({this.messages = const [], this.sendResult = const Result.ok(null)});

  final List<CircleMessage> messages;
  final Result<void> sendResult;
  final sent = <(String, String)>[];
  String? listedFor;

  @override
  Future<Result<List<CircleMessage>>> listMessages({required String careRecipientId}) async {
    listedFor = careRecipientId;
    return Result.ok(messages);
  }

  @override
  Future<Result<void>> sendMessage({required String careRecipientId, required String body}) async {
    sent.add((careRecipientId, body));
    return sendResult;
  }
}

CircleMessage _message(String id, DateTime at) => CircleMessage(
  id: id,
  careRecipientId: 'cr-1',
  authorId: 'kate',
  authorName: 'Kate',
  body: 'Bonjour',
  createdAt: at,
  isMine: false,
);

AppError _error<T>(Result<T> r) =>
    r.when(ok: (_) => fail('Une erreur était attendue'), err: (e) => e);

void main() {
  group('ListCircleMessages', () {
    test('rend le fil du plus ancien au plus récent, pour la lecture', () async {
      final repository = _FakeRepository(
        messages: [
          _message('m2', DateTime.utc(2026, 12, 6, 10, 40)),
          _message('m1', DateTime.utc(2026, 12, 6, 10, 2)),
        ],
      );

      final result = await makeListCircleMessages(repository: repository)(
        careRecipientId: ' cr-1 ',
      );

      expect(repository.listedFor, 'cr-1');
      expect(result.when(ok: (m) => m.map((e) => e.id).toList(), err: (_) => null), ['m1', 'm2']);
    });

    test('refuse une personne aidée vide sans appeler la base', () async {
      final repository = _FakeRepository();

      final error = _error(
        await makeListCircleMessages(repository: repository)(careRecipientId: ' '),
      );

      expect(error.code, AppErrorCode.validation);
      expect(repository.listedFor, isNull);
    });
  });

  group('SendCircleMessage', () {
    test('envoie le texte sans les espaces autour', () async {
      final repository = _FakeRepository();

      final result = await makeSendCircleMessage(repository: repository)(
        careRecipientId: 'cr-1',
        body: '  Je prends les courses mardi.  ',
      );

      expect(result.isOk, isTrue);
      expect(repository.sent, [('cr-1', 'Je prends les courses mardi.')]);
    });

    test('refuse un message vide', () async {
      final repository = _FakeRepository();

      final error = _error(
        await makeSendCircleMessage(repository: repository)(careRecipientId: 'cr-1', body: ' \n '),
      );

      expect(error.code, AppErrorCode.validation);
      expect(error.message, 'Écris ton message avant de l\'envoyer.');
      expect(repository.sent, isEmpty);
    });

    test('refuse un message trop long, comme la base', () async {
      final repository = _FakeRepository();

      final ok = await makeSendCircleMessage(repository: repository)(
        careRecipientId: 'cr-1',
        body: 'a' * circleMessageMaxLength,
      );
      final error = _error(
        await makeSendCircleMessage(repository: repository)(
          careRecipientId: 'cr-1',
          body: 'a' * (circleMessageMaxLength + 1),
        ),
      );

      expect(ok.isOk, isTrue);
      expect(error.code, AppErrorCode.validation);
      expect(error.message, 'Ton message dépasse 2000 caractères. Raccourcis-le.');
      expect(repository.sent, hasLength(1));
    });

    test('refuse une personne aidée vide', () async {
      final repository = _FakeRepository();

      final error = _error(
        await makeSendCircleMessage(repository: repository)(careRecipientId: '', body: 'Bonjour'),
      );

      expect(error.code, AppErrorCode.validation);
      expect(repository.sent, isEmpty);
    });

    test('rend l\'erreur du repository telle quelle', () async {
      const forbidden = AppError(AppErrorCode.forbidden, 'Non.');
      final repository = _FakeRepository(sendResult: const Result.err(forbidden));

      final error = _error(
        await makeSendCircleMessage(repository: repository)(
          careRecipientId: 'cr-1',
          body: 'Bonjour',
        ),
      );

      expect(error, forbidden);
    });
  });

  group('circleMessageAuthorName', () {
    test('préfère le pseudo, puis le prénom du nom complet, puis « Un proche »', () {
      expect(circleMessageAuthorName(displayName: ' Kate ', fullName: 'Kate Martin'), 'Kate');
      expect(circleMessageAuthorName(displayName: null, fullName: 'Maxime Martin'), 'Maxime');
      expect(circleMessageAuthorName(displayName: '  ', fullName: null), 'Un proche');
    });
  });
}
