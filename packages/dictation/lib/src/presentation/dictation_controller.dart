import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/proposals.dart';
import '../domain/repositories/audio_recorder.dart';
import '../domain/repositories/transcriber.dart';
import '../domain/usecases/dictate_and_extract.dart';

enum DictationStep { ready, recording, processing, done, failed }

/// Mène une dictée de l'écran : micro, puis transcription et extraction.
class DictationController extends ChangeNotifier {
  DictationController({
    required this.careRecipientId,
    required this.recorder,
    required this.dictateAndExtract,
  });

  final String careRecipientId;
  final AudioRecorder recorder;
  final DictateAndExtract dictateAndExtract;

  DictationStep step = DictationStep.ready;

  /// Texte cumulé reçu en direct pendant l'enregistrement.
  String liveTranscript = '';

  /// Rempli à l'étape [DictationStep.done].
  Dictation? dictation;

  /// Rempli à l'étape [DictationStep.failed].
  AppError? error;

  bool _disposed = false;
  Future<Result<Dictation>>? _sessionFuture;
  DictationCancellation? _cancellation;

  Future<void> start() async {
    if (step != DictationStep.ready) return;
    // Bascule tout de suite : un double appui n'ouvre pas le micro deux fois.
    _go(DictationStep.processing);
    final started = await recorder.start();
    if (started case Err(error: final e)) return _fail(e);

    final cancellation = DictationCancellation();
    _cancellation = cancellation;
    liveTranscript = '';
    final future = dictateAndExtract(
      careRecipientId: careRecipientId,
      audio: recorder.audio,
      cancellation: cancellation,
      onPartial: (partial) {
        if (_disposed || step != DictationStep.recording) return;
        liveTranscript = partial;
        notifyListeners();
      },
    );
    _sessionFuture = future;
    unawaited(
      future.then((result) {
        if (_disposed) return;
        if (result case Err(error: final e)) {
          if (step == DictationStep.recording) {
            recorder.stop();
            _fail(e);
          }
        }
      }),
    );

    _go(DictationStep.recording);
  }

  Future<void> stop() async {
    if (step != DictationStep.recording) return;
    _go(DictationStep.processing);
    await recorder.stop();
    final result =
        await (_sessionFuture ??
            Future.value(
              const Result.err(
                AppError(
                  AppErrorCode.unexpected,
                  "La dictée s'est arrêtée avant la fin. Réessaie.",
                ),
              ),
            ));
    if (_disposed) return;
    switch (result) {
      case Err(error: final e):
        _fail(e);
      case Ok(:final value):
        dictation = value;
        _go(DictationStep.done);
    }
  }

  void retry() {
    liveTranscript = '';
    dictation = null;
    error = null;
    _sessionFuture = null;
    _go(DictationStep.ready);
  }

  void _fail(AppError e) {
    error = e;
    _go(DictationStep.failed);
  }

  void _go(DictationStep next) {
    // L'écran peut se fermer pendant la dictée : la réponse arrive alors trop tard.
    if (_disposed) return;
    step = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancellation?.cancel();
    // Quitter l'écran en pleine dictée ne doit pas laisser le micro ouvert.
    if (step == DictationStep.recording || step == DictationStep.processing) {
      recorder.stop();
    }
    super.dispose();
  }
}
