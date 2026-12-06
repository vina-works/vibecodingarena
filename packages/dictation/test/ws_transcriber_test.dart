import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/data/repositories/ws_transcriber.dart';
import 'package:vca_dictation/src/domain/repositories/transcriber.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeTranscriptionChannel implements TranscriptionChannel {
  final sent = <Object?>[];
  final _controller = StreamController<Object?>();
  bool closed = false;

  @override
  Stream<Object?> get messages => _controller.stream;

  @override
  void send(Object? message) {
    sent.add(message);
  }

  @override
  Future<void> close() async {
    closed = true;
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  void receive(String message) {
    _controller.add(message);
  }

  void simulateClose() {
    _controller.close();
  }
}

Future<Result<String>> _okToken() async => const Result.ok('jeton-stt');

void main() {
  test(
      "ordre auth/start/trames binaires/end, cumul du texte, taille des trames et tampon des octets impairs",
      () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
    );

    final partials = <String>[];
    final audioController = StreamController<Uint8List>();

    // Chunk 1 : 10241 octets (1 trame de 10240 + 1 octet impair dans le tampon)
    // Chunk 2 : 10242 octets (1 octet tamponné + 10242 = 10243 -> 1 trame de 10240 + 3 octets)
    // Fin du flux : 3 octets dans le tampon -> tronqué à 2 octets (nombre pair)
    final chunk1 = Uint8List(10241)..fillRange(0, 10241, 1);
    final chunk2 = Uint8List(10242)..fillRange(0, 10242, 2);

    final future = transcriber.transcribeStream(
      audio: audioController.stream,
      onPartial: partials.add,
    );

    // 1. Auth envoyé
    await pumpEventQueue();
    expect(channel.sent.length, 1);
    final authMsg = jsonDecode(channel.sent[0] as String);
    expect(authMsg, {'type': 'auth', 'token': 'jeton-stt'});

    // 2. Réponse auth_ok -> doit envoyer start
    channel.receive(jsonEncode({'type': 'auth_ok'}));
    await pumpEventQueue();
    expect(channel.sent.length, 2);
    final startMsg = jsonDecode(channel.sent[1] as String);
    expect(startMsg, {
      'type': 'start',
      'language': 'fr-FR',
      'sample_rate': 16000,
      'encoding': 'pcm_s16le',
    });

    // 3. Réponse ready -> prêt pour l'audio
    channel.receive(jsonEncode({'type': 'ready'}));
    await pumpEventQueue();

    // 4. Envoi du premier chunk (10241 octets)
    audioController.add(chunk1);
    await pumpEventQueue();
    // Doit avoir envoyé exactement 1 trame de 10240 octets
    expect(channel.sent.length, 3);
    expect(channel.sent[2], isA<Uint8List>());
    expect((channel.sent[2] as Uint8List).length, 10240);

    // Partiel reçu pendant l'enregistrement
    channel.receive(jsonEncode({'type': 'partial', 'text': 'Bonjour', 'seq': 1}));
    await pumpEventQueue();
    expect(partials, ['Bonjour']);

    // 5. Envoi du deuxième chunk (10242 octets)
    audioController.add(chunk2);
    await pumpEventQueue();
    // 1 octet restant + 10242 = 10243 -> 1 trame de 10240 envoyée, 3 octets restants
    expect(channel.sent.length, 4);
    expect(channel.sent[3], isA<Uint8List>());
    expect((channel.sent[3] as Uint8List).length, 10240);

    // Deuxième partiel cumulé
    channel.receive(
        jsonEncode({'type': 'partial', 'text': 'Bonjour tout le monde', 'seq': 2}));
    await pumpEventQueue();
    expect(partials, ['Bonjour', 'Bonjour tout le monde']);

    // 6. Fin de l'audio
    await audioController.close();
    await pumpEventQueue();

    // 3 octets dans le tampon -> tronqué à 2 octets pairs, puis message 'end'
    expect(channel.sent.length, 6);
    expect(channel.sent[4], isA<Uint8List>());
    expect((channel.sent[4] as Uint8List).length, 2);
    expect(jsonDecode(channel.sent[5] as String), {'type': 'end'});

    // 7. Message final reçu du serveur
    channel.receive(jsonEncode({'type': 'final', 'text': 'Bonjour tout le monde.'}));
    final result = await future;

    expect((result as Ok<String>).value, 'Bonjour tout le monde.');
    expect(channel.closed, isTrue);
  });

  test('erreur busy traduit le code en constante française et ferme le canal', () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
    );

    final future = transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );

    await pumpEventQueue();
    channel.receive(jsonEncode({
      'type': 'error',
      'code': 'busy',
      'message': 'Server busy English message to be ignored',
    }));

    final result = await future;
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, 'Le serveur de dictée est occupé. Réessaie dans un instant.');
    expect(channel.closed, isTrue);
  });

  test('fermeture de la socket sans final donne une phrase claire et ferme le canal', () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
    );

    final future = transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );

    await pumpEventQueue();
    channel.receive(jsonEncode({'type': 'auth_ok'}));
    await pumpEventQueue();
    channel.simulateClose();

    final result = await future;
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, "La dictée s'est arrêtée avant la fin. Réessaie.");
    expect(channel.closed, isTrue);
  });

  test('erreur invalid_config renvoie un code validation traduit en français', () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
    );

    final future = transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );

    await pumpEventQueue();
    channel.receive(jsonEncode({
      'type': 'error',
      'code': 'invalid_config',
      'message': 'Invalid config in english',
    }));

    final result = await future;
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.validation);
    expect(error.message, "La dictée n'est pas bien configurée. Signale-le à l'équipe.");
  });

  test('erreur avec code inconnu ou absent renvoie la phrase par défaut', () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
    );

    final future = transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );

    await pumpEventQueue();
    channel.receive(jsonEncode({
      'type': 'error',
      'code': 'unexpected_custom_code',
      'message': 'Something broke',
    }));

    final result = await future;
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, "La dictée s'est arrêtée avant la fin. Réessaie.");
  });

  test('un connect dont le futur ne se complète jamais échoue après le délai', () async {
    final completer = Completer<Result<TranscriptionChannel>>();
    final transcriber = WsTranscriber(
      connect: () => completer.future,
      getToken: _okToken,
      handshakeTimeout: const Duration(milliseconds: 50),
    );

    final future = transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );

    final result = await future.timeout(
      const Duration(milliseconds: 200),
      onTimeout: () => throw TimeoutException('Le connect ne se termine jamais sans borne.'),
    );
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, 'Le serveur de dictée ne répond pas. Réessaie.');
  });

  test('une authentification sans réponse échoue après le délai', () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
      handshakeTimeout: const Duration(milliseconds: 50),
    );

    final future = transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );

    final result = await future;
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, 'Le serveur de dictée ne répond pas. Réessaie.');
    expect(channel.closed, isTrue);
  });

  test('un final sans réponse échoue après le délai', () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
      finalTimeout: const Duration(milliseconds: 50),
    );

    final audioController = StreamController<Uint8List>();
    final future = transcriber.transcribeStream(
      audio: audioController.stream,
    );

    await pumpEventQueue();
    channel.receive(jsonEncode({'type': 'auth_ok'}));
    await pumpEventQueue();
    channel.receive(jsonEncode({'type': 'ready'}));
    await pumpEventQueue();

    await audioController.close();
    await pumpEventQueue();
    expect(jsonDecode(channel.sent.last as String), {'type': 'end'});

    final result = await future;
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, 'Le serveur de dictée ne répond pas. Réessaie.');
    expect(channel.closed, isTrue);
  });

  test("annulation pendant l'attente du final : le canal est fermé, aucun end envoyé, Err rendu",
      () async {
    final channel = _FakeTranscriptionChannel();
    final cancellation = DictationCancellation();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
      finalTimeout: const Duration(milliseconds: 50),
    );

    final audioController = StreamController<Uint8List>();
    final future = transcriber.transcribeStream(
      audio: audioController.stream,
      cancellation: cancellation,
    );

    await pumpEventQueue();
    channel.receive(jsonEncode({'type': 'auth_ok'}));
    await pumpEventQueue();
    channel.receive(jsonEncode({'type': 'ready'}));
    await pumpEventQueue();

    // L'aidant quitte l'écran : annulation déclenchée
    cancellation.cancel();
    await audioController.close();
    await pumpEventQueue();

    final result = await future;
    expect(result, isA<Err<String>>());
    final error = (result as Err<String>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, 'Dictée interrompue.');
    expect(channel.closed, isTrue);
    final sentTypes = channel.sent
        .whereType<String>()
        .map((s) => jsonDecode(s) as Map<String, dynamic>)
        .map((m) => m['type']);
    expect(sentTypes, isNot(contains('end')));
  });

  group('sttStreamUri', () {
    test('force wss:// pour les hôtes distants même en http:// ou ws://', () {
      expect(
        sttStreamUri('http://hote:8010'),
        Uri.parse('wss://hote:8010/stt/stream'),
      );
      expect(
        sttStreamUri('ws://hote:8010'),
        Uri.parse('wss://hote:8010/stt/stream'),
      );
    });

    test('autorise ws:// uniquement pour les adresses locales', () {
      expect(
        sttStreamUri('http://127.0.0.1:8010'),
        Uri.parse('ws://127.0.0.1:8010/stt/stream'),
      );
      expect(
        sttStreamUri('http://localhost:8010'),
        Uri.parse('ws://localhost:8010/stt/stream'),
      );
      expect(
        sttStreamUri('http://10.0.2.2:8010'),
        Uri.parse('ws://10.0.2.2:8010/stt/stream'),
      );
    });

    test('convertit https:// en wss:// et ajoute /stt/stream', () {
      expect(
        sttStreamUri('https://hote'),
        Uri.parse('wss://hote/stt/stream'),
      );
    });

    test("ne double pas le suffixe si l'URL finit déjà par /stt/stream", () {
      expect(
        sttStreamUri('https://hote/stt/stream'),
        Uri.parse('wss://hote/stt/stream'),
      );
      expect(
        sttStreamUri('http://127.0.0.1:8010/stt/stream/'),
        Uri.parse('ws://127.0.0.1:8010/stt/stream'),
      );
    });

    test('retire les barres obliques finales sans produire de double barre', () {
      expect(
        sttStreamUri('http://127.0.0.1:8010/'),
        Uri.parse('ws://127.0.0.1:8010/stt/stream'),
      );
      expect(
        sttStreamUri('https://hote///'),
        Uri.parse('wss://hote/stt/stream'),
      );
    });

    test("une chaîne vide retourne une URI vide sans lever d'exception", () {
      expect(sttStreamUri(''), Uri());
      expect(sttStreamUri('   '), Uri());
    });
  });

  test("erreur du fournisseur de jeton : aucun socket ouvert", () async {
    var connectCalls = 0;
    final transcriber = WsTranscriber(
      connect: () async {
        connectCalls++;
        return Result.ok(_FakeTranscriptionChannel());
      },
      getToken: () async => const Result.err(
        AppError(AppErrorCode.unauthenticated, 'Reconnecte-toi.'),
      ),
    );

    final res = await transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );
    expect(connectCalls, 0);
    expect(res, isA<Err<String>>());
    expect((res as Err<String>).error.code, AppErrorCode.unauthenticated);
  });

  test("jeton refusé ou expiré avant auth_ok renvoie unauthenticated en français", () async {
    final channel = _FakeTranscriptionChannel();
    final transcriber = WsTranscriber(
      connect: () async => Result.ok(channel),
      getToken: _okToken,
    );

    final future = transcriber.transcribeStream(
      audio: const Stream<Uint8List>.empty(),
    );
    await pumpEventQueue();
    channel.simulateClose();

    final res = await future;
    expect(res, isA<Err<String>>());
    final err = (res as Err<String>).error;
    expect(err.code, AppErrorCode.unauthenticated);
    expect(err.message, "L'autorisation de dictée a expiré, réessaie.");
  });

  group('sttEnabled', () {
    test('configuré active la dictée y compris en production', () {
      expect(sttEnabled(configured: true), isTrue);
    });

    test('non configuré garde la dictée désactivée', () {
      expect(sttEnabled(configured: false), isFalse);
    });
  });
}
