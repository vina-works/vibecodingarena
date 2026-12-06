import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:vca_shared/vca_shared.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/repositories/transcriber.dart';
import 'supabase_stt_token_provider.dart';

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

const _cancelledError = AppError(
  AppErrorCode.unexpected,
  'Dictée interrompue.',
);

const _expiredTokenError = AppError(
  AppErrorCode.unauthenticated,
  "L'autorisation de dictée a expiré, réessaie.",
);

/// Traduit un code d'erreur du protocole STT en phrase française sans dépendre du serveur.
AppError _errorFromCode(String? code) => switch (code) {
      'busy' => const AppError(
          AppErrorCode.unexpected,
          'Le serveur de dictée est occupé. Réessaie dans un instant.',
        ),
      'idle_timeout' => const AppError(
          AppErrorCode.unexpected,
          "Je n'ai rien entendu. Réessaie en parlant près du téléphone.",
        ),
      'audio_too_long' => const AppError(
          AppErrorCode.unexpected,
          'Ta dictée est trop longue. Coupe-la en plusieurs messages plus courts.',
        ),
      'invalid_config' => const AppError(
          AppErrorCode.validation,
          "La dictée n'est pas bien configurée. Signale-le à l'équipe.",
        ),
      'invalid_pcm' => const AppError(
          AppErrorCode.unexpected,
          "Le son n'a pas pu être lu. Réessaie.",
        ),
      'upstream_unavailable' => const AppError(
          AppErrorCode.unexpected,
          'Le serveur de dictée ne répond pas. Réessaie.',
        ),
      _ => _interruptedError,
    };

const _loopbackHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};

/// Convertit l'URL brute du serveur STT en URI WebSocket chiffrée (`wss`) pointant sur `/stt/stream`.
///
/// Force le schéma chiffré `wss` pour tout hôte distant ; le schéma non chiffré
/// reste toléré uniquement pour les adresses locales de développement (`localhost`,
/// `127.0.0.1`, `::1`, `10.0.2.2`).
/// Retire les barres obliques finales et ajoute `/stt/stream` s'il n'est pas déjà présent.
/// Si la chaîne est vide ou ne contient que des espaces, retourne une URI vide [Uri()] sans
/// lever d'exception pour éviter de bloquer l'application sur une configuration absente.
Uri sttStreamUri(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return Uri();
  final parsed = Uri.parse(trimmed);
  final isLocal = _loopbackHosts.contains(parsed.host.toLowerCase());
  final scheme = switch (parsed.scheme.toLowerCase()) {
    'https' || 'wss' => 'wss',
    'http' || 'ws' => isLocal ? 'ws' : 'wss',
    final other => other,
  };
  var path = parsed.path.replaceAll(RegExp(r'/+$'), '');
  if (!path.endsWith('/stt/stream')) {
    path = '$path/stt/stream';
  }
  return parsed.replace(scheme: scheme, path: path);
}

/// Détermine si la dictée STT est active selon la configuration.
///
/// L'authentification passe désormais par un jeton court terme émis après
/// la session Supabase ; aucun secret statique n'est embarqué dans l'app.
bool sttEnabled({required bool configured}) => configured;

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
    required this.getToken,
    this.language = 'fr-FR',
    this.handshakeTimeout = const Duration(seconds: 10),
    this.finalTimeout = const Duration(seconds: 20),
  });

  final Future<Result<TranscriptionChannel>> Function() connect;
  final SttTokenProvider getToken;
  final String language;
  final Duration handshakeTimeout;
  final Duration finalTimeout;

  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async {
    if (cancellation?.isCancelled ?? false) {
      return const Result.err(_cancelledError);
    }

    final Result<String> tokenResult;
    try {
      final tokenFuture = getToken().timeout(
        handshakeTimeout,
        onTimeout: () => const Result.err(_timeoutError),
      );
      if (cancellation != null) {
        tokenResult = await Future.any([
          tokenFuture,
          cancellation.whenCancelled
              .then((_) => const Result<String>.err(_cancelledError)),
        ]);
      } else {
        tokenResult = await tokenFuture;
      }
    } catch (_) {
      return const Result.err(_interruptedError);
    }

    final String token;
    switch (tokenResult) {
      case Err(:final error):
        return Result.err(error);
      case Ok(:final value):
        token = value;
    }

    if (cancellation?.isCancelled ?? false) {
      return const Result.err(_cancelledError);
    }

    final Result<TranscriptionChannel> connected;
    try {
      // Borne la connexion (y compris channel.ready) pour éviter d'attendre le délai TCP système.
      final connectFuture = connect().timeout(
        handshakeTimeout,
        onTimeout: () => const Result.err(_timeoutError),
      );
      if (cancellation != null) {
        connected = await Future.any([
          connectFuture,
          cancellation.whenCancelled
              .then((_) => const Result<TranscriptionChannel>.err(_cancelledError)),
        ]);
      } else {
        connected = await connectFuture;
      }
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

    if (cancellation?.isCancelled ?? false) {
      await channel.close();
      return const Result.err(_cancelledError);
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

    // Réaction immédiate à l'annulation pour fermer le canal sans attendre le serveur.
    unawaited(
      cancellation?.whenCancelled.then((_) {
        fail(_cancelledError);
      }),
    );

    final sub = channel.messages.listen(
      (msg) {
        try {
          if (msg is! String) return;
          final decoded = jsonDecode(msg);
          if (decoded is! Map<String, dynamic>) return;
          final type = decoded['type'] as String?;
          if (type == 'error') {
            final code = decoded['code'] as String?;
            fail(_errorFromCode(code));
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
        if (!gotFinal && !(cancellation?.isCancelled ?? false)) {
          fail(authOkCompleter.isCompleted ? _interruptedError : _expiredTokenError);
        }
      },
    );

    try {
      // 1. Authentification par jeton court terme : borne le délai sur socket muette.
      channel.send(jsonEncode({'type': 'auth', 'token': token}));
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
      final audioDone = Completer<void>();
      final audioSub = audio.listen(
        (chunk) {
          if (resultCompleter.isCompleted || (cancellation?.isCancelled ?? false)) return;
          builder.add(chunk);
          while (builder.length >= _frameSize) {
            if (resultCompleter.isCompleted || (cancellation?.isCancelled ?? false)) break;
            final bytes = builder.takeBytes();
            channel.send(Uint8List.sublistView(bytes, 0, _frameSize));
            if (bytes.length > _frameSize) {
              builder.add(Uint8List.sublistView(bytes, _frameSize));
            }
          }
        },
        onError: (_) {
          if (!audioDone.isCompleted) audioDone.complete();
        },
        onDone: () {
          if (!audioDone.isCompleted) audioDone.complete();
        },
        cancelOnError: true,
      );

      await Future.any([audioDone.future, resultCompleter.future]);
      await audioSub.cancel();
      if (resultCompleter.isCompleted) return await resultCompleter.future;

      // 4. Envoi des octets restants (toujours un nombre pair d'octets) puis end si non annulé.
      if (!resultCompleter.isCompleted && !(cancellation?.isCancelled ?? false)) {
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
      if (cancellation?.isCancelled ?? false) {
        return const Result.err(_cancelledError);
      }
      return const Result.err(_interruptedError);
    } finally {
      await sub.cancel();
      await channel.close();
    }
  }
}
