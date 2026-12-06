import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:vca_shared/vca_shared.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/repositories/transcriber.dart';

/// Taille d'une trame audio : 320 ms à 16 kHz en PCM 16 bits mono = 10 240 octets.
const _frameSize = 10240;

const _interruptedError = AppError(
  AppErrorCode.unexpected,
  "La dictée s'est arrêtée avant la fin. Réessaie.",
);

const _timeoutError = AppError(
  AppErrorCode.unexpected,
  'Le serveur de dictée ne répond pas. Réessaie.',
);

/// Convertit l'URL brute du serveur STT en URI WebSocket pointant sur `/stt/stream`.
///
/// Accepte les adresses HTTP (`http://` converti en `ws://`) et HTTPS (`https://` converti en `wss://`),
/// ainsi que les adresses WebSocket existantes (`ws://`, `wss://`).
/// Retire les barres obliques finales et ajoute `/stt/stream` s'il n'est pas déjà présent.
/// Si la chaîne est vide ou ne contient que des espaces, retourne une URI vide [Uri()] sans
/// lever d'exception pour éviter de bloquer l'application sur une configuration absente.
Uri sttStreamUri(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return Uri();
  var url = trimmed;
  if (url.startsWith('http://')) {
    url = 'ws://${url.substring(7)}';
  } else if (url.startsWith('https://')) {
    url = 'wss://${url.substring(8)}';
  }
  url = url.replaceAll(RegExp(r'/+$'), '');
  if (!url.endsWith('/stt/stream')) {
    url = '$url/stt/stream';
  }
  return Uri.parse(url);
}

/// Canal de transport abstrait pour tester le protocole STT sans réseau.
abstract interface class TranscriptionChannel {
  Stream<Object?> get messages;
  void send(Object? message);
  Future<void> close();
}

/// Enveloppe un WebSocket réel pour le transport de la transcription.
class WebSocketTranscriptionChannel implements TranscriptionChannel {
  WebSocketTranscriptionChannel(this._channel);

  final WebSocketChannel _channel;

  @override
  Stream<Object?> get messages => _channel.stream;

  @override
  void send(Object? message) => _channel.sink.add(message);

  @override
  Future<void> close() => _channel.sink.close();
}

/// Transcripteur STT en streaming via WebSocket.
class WsTranscriber implements Transcriber {
  WsTranscriber({
    required this.connect,
    required this.apiKey,
    this.language = 'fr-FR',
    this.handshakeTimeout = const Duration(seconds: 10),
    this.finalTimeout = const Duration(seconds: 20),
  });

  final Future<Result<TranscriptionChannel>> Function() connect;
  final String apiKey;
  final String language;
  final Duration handshakeTimeout;
  final Duration finalTimeout;

  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
  }) async {
    final Result<TranscriptionChannel> connected;
    try {
      connected = await connect();
    } catch (_) {
      return const Result.err(_interruptedError);
    }

    final TranscriptionChannel channel;
    switch (connected) {
      case Err(:final error):
        return Result.err(error);
      case Ok(:final value):
        channel = value;
    }

    final authOkCompleter = Completer<void>();
    final readyCompleter = Completer<void>();
    final resultCompleter = Completer<Result<String>>();

    bool gotFinal = false;

    void finish(Result<String> res) {
      if (!resultCompleter.isCompleted) {
        resultCompleter.complete(res);
      }
    }

    void fail(AppError err) {
      finish(Result.err(err));
    }

    final sub = channel.messages.listen(
      (msg) {
        try {
          if (msg is! String) return;
          final decoded = jsonDecode(msg);
          if (decoded is! Map<String, dynamic>) return;
          final type = decoded['type'] as String?;
          if (type == 'error') {
            final code = decoded['code'] as String? ?? '';
            final message = decoded['message'] as String? ?? _interruptedError.message;
            final errCode = code == 'invalid_config'
                ? AppErrorCode.validation
                : AppErrorCode.unexpected;
            fail(AppError(errCode, message));
            return;
          }
          if (type == 'auth_ok') {
            if (!authOkCompleter.isCompleted) authOkCompleter.complete();
          } else if (type == 'ready') {
            if (!readyCompleter.isCompleted) readyCompleter.complete();
          } else if (type == 'partial') {
            final text = decoded['text'] as String? ?? '';
            onPartial?.call(text);
          } else if (type == 'final') {
            gotFinal = true;
            final text = decoded['text'] as String? ?? '';
            finish(Result.ok(text));
          }
        } catch (_) {
          fail(_interruptedError);
        }
      },
      onError: (_) {
        fail(_interruptedError);
      },
      onDone: () {
        if (!gotFinal) {
          fail(_interruptedError);
        }
      },
    );

    try {
      // 1. Authentification : borne le délai pour éviter un blocage sur socket muette.
      channel.send(jsonEncode({'type': 'auth', 'api_key': apiKey}));
      await Future.any([authOkCompleter.future, resultCompleter.future])
          .timeout(handshakeTimeout, onTimeout: () {
        fail(_timeoutError);
      });
      if (resultCompleter.isCompleted) return await resultCompleter.future;

      // 2. Démarrage de la session : borne aussi l'attente du signal ready.
      channel.send(jsonEncode({
        'type': 'start',
        'language': language,
        'sample_rate': 16000,
        'encoding': 'pcm_s16le',
      }));
      await Future.any([readyCompleter.future, resultCompleter.future])
          .timeout(handshakeTimeout, onTimeout: () {
        fail(_timeoutError);
      });
      if (resultCompleter.isCompleted) return await resultCompleter.future;

      // 3. Découpage du flux audio en trames de 10 240 octets
      final builder = BytesBuilder(copy: false);
      await for (final chunk in audio) {
        if (resultCompleter.isCompleted) break;
        builder.add(chunk);
        while (builder.length >= _frameSize) {
          if (resultCompleter.isCompleted) break;
          final bytes = builder.takeBytes();
          channel.send(Uint8List.sublistView(bytes, 0, _frameSize));
          if (bytes.length > _frameSize) {
            builder.add(Uint8List.sublistView(bytes, _frameSize));
          }
        }
      }

      // 4. Envoi des octets restants (toujours un nombre pair d'octets) puis end
      if (!resultCompleter.isCompleted) {
        final remaining = builder.takeBytes();
        final evenLength = remaining.length - (remaining.length % 2);
        if (evenLength > 0) {
          channel.send(Uint8List.sublistView(remaining, 0, evenLength));
        }
        channel.send(jsonEncode({'type': 'end'}));
      }

      // 5. Attente du résultat final avec délai pour libérer l'utilisateur si le serveur tarde.
      return await resultCompleter.future.timeout(
        finalTimeout,
        onTimeout: () {
          fail(_timeoutError);
          return const Result.err(_timeoutError);
        },
      );
    } catch (_) {
      return const Result.err(_interruptedError);
    } finally {
      await sub.cancel();
      await channel.close();
    }
  }
}
