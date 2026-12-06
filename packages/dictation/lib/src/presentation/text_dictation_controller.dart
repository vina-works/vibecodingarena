import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/repositories/audio_recorder.dart';
import '../domain/repositories/transcriber.dart';
import '../domain/usecases/transcribe_text.dart';

enum TextDictationStatus { idle, starting, recording, finishing, failed }

/// Pilote une dictée vocale en streaming destinée à remplir un champ texte.
class TextDictationController extends ChangeNotifier {
  TextDictationController({
    required this._recorder,
    required this._transcribe,
  });

  final AudioRecorder _recorder;
  final TranscribeText _transcribe;

  TextDictationStatus status = TextDictationStatus.idle;
  String liveTranscript = '';
  AppError? error;

  bool _disposed = false;
  Future<Result<String>>? _sessionFuture;
  DictationCancellation? _cancellation;

  bool get isRecording => status == TextDictationStatus.recording;
  bool get isBusy =>
      status == TextDictationStatus.starting ||
      status == TextDictationStatus.finishing;
  bool get isActive =>
      status == TextDictationStatus.starting ||
      status == TextDictationStatus.recording ||
      status == TextDictationStatus.finishing;

  Future<void> start() async {
    if (isActive) return;
    error = null;
    liveTranscript = '';
    _go(TextDictationStatus.starting);

    final started = await _recorder.start();
    if (_disposed) {
      await _recorder.stop();
      return;
    }
    if (started case Err(error: final e)) {
      _fail(e);
      return;
    }

    final cancellation = DictationCancellation();
    _cancellation = cancellation;
    final future = _transcribe(
      audio: _recorder.audio,
      cancellation: cancellation,
      onPartial: (partial) {
        if (_disposed || status != TextDictationStatus.recording) return;
        liveTranscript = partial;
        notifyListeners();
      },
    );
    _sessionFuture = future;
    future.then((result) {
      if (_disposed || cancellation.isCancelled) return;
      if (result case Err(error: final e)) {
        if (status == TextDictationStatus.recording) {
          _recorder.stop();
          _fail(e);
        }
      }
    });

    _go(TextDictationStatus.recording);
  }

  Future<String?> stop() async {
    if (status != TextDictationStatus.recording) return null;
    final cancellation = _cancellation;
    final sessionFuture = _sessionFuture;
    _go(TextDictationStatus.finishing);

    await _recorder.stop();
    final result = await (sessionFuture ??
        Future.value(const Result<String>.err(AppError(
          AppErrorCode.unexpected,
          "La dictée s'est arrêtée avant la fin. Réessaie.",
        ))));
    if (_disposed || (cancellation?.isCancelled ?? false)) return null;

    switch (result) {
      case Err(error: final e):
        _fail(e);
        return null;
      case Ok(:final value):
        liveTranscript = '';
        error = null;
        _sessionFuture = null;
        _cancellation = null;
        _go(TextDictationStatus.idle);
        return value;
    }
  }

  Future<void> cancel() async {
    final wasActive = isActive;
    _cancellation?.cancel();
    _cancellation = null;
    _sessionFuture = null;
    liveTranscript = '';
    error = null;
    _go(TextDictationStatus.idle);
    if (wasActive) {
      await _recorder.stop();
    }
  }

  void clearError() {
    if (status != TextDictationStatus.failed) return;
    error = null;
    liveTranscript = '';
    _go(TextDictationStatus.idle);
  }

  void _fail(AppError e) {
    _sessionFuture = null;
    _cancellation = null;
    error = e;
    _go(TextDictationStatus.failed);
  }

  void _go(TextDictationStatus next) {
    if (_disposed) return;
    status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancellation?.cancel();
    if (isActive) {
      _recorder.stop();
    }
    super.dispose();
  }
}
