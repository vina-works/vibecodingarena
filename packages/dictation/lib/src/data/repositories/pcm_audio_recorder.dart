import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart' as record;
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/audio_recorder.dart';

const microphonePermissionDeniedError = AppError(
  AppErrorCode.forbidden,
  "L'accès au micro a été refusé. Autorise-le dans les réglages du téléphone pour dicter.",
);

const microphoneUnavailableError = AppError(
  AppErrorCode.unexpected,
  "Impossible d'accéder au micro du téléphone. Réessaie.",
);

/// Interface interne permettant de tester la capture micro sans matériel réel.
abstract interface class MicrophoneCapture {
  Future<bool> hasPermission();
  Future<Stream<Uint8List>> startStream();
  Future<void> stop();
  Future<void> dispose();
}

/// Implémentation réelle de la capture micro avec le plugin record.
class RecordMicrophoneCapture implements MicrophoneCapture {
  RecordMicrophoneCapture([record.AudioRecorder? recorder])
      : _recorder = recorder ?? record.AudioRecorder();

  final record.AudioRecorder _recorder;

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<Stream<Uint8List>> startStream() => _recorder.startStream(
        const record.RecordConfig(
          encoder: record.AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );

  @override
  Future<void> stop() => _recorder.stop();

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Enregistreur audio PCM 16 bits, 16 kHz, mono.
class PcmAudioRecorder implements AudioRecorder {
  PcmAudioRecorder({MicrophoneCapture? capture})
      : _capture = capture ?? RecordMicrophoneCapture();

  final MicrophoneCapture _capture;
  StreamController<Uint8List>? _controller;
  StreamSubscription<Uint8List>? _subscription;

  @override
  Stream<Uint8List> get audio => _controller?.stream ?? const Stream.empty();

  @override
  Future<Result<void>> start() async {
    try {
      final permitted = await _capture.hasPermission();
      if (!permitted) {
        return const Result.err(microphonePermissionDeniedError);
      }
      final stream = await _capture.startStream();
      await _subscription?.cancel();
      if (_controller != null && !_controller!.isClosed) {
        await _controller!.close();
      }
      final controller = StreamController<Uint8List>();
      _controller = controller;
      _subscription = stream.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
      return const Result.ok(null);
    } catch (_) {
      return const Result.err(microphoneUnavailableError);
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _capture.stop();
    } catch (_) {
      // Ignoré lors de l'arrêt du micro.
    } finally {
      await _subscription?.cancel();
      _subscription = null;
      if (_controller != null && !_controller!.isClosed) {
        await _controller!.close();
      }
    }
  }
}
