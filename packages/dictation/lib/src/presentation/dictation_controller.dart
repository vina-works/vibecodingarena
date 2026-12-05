import 'package:flutter/foundation.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/proposals.dart';
import '../domain/repositories/audio_recorder.dart';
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

  /// Rempli à l'étape [DictationStep.done].
  Dictation? dictation;

  /// Rempli à l'étape [DictationStep.failed].
  AppError? error;

  bool _disposed = false;

  Future<void> start() async {
    if (step != DictationStep.ready) return;
    // Bascule tout de suite : un double appui n'ouvre pas le micro deux fois.
    _go(DictationStep.processing);
    final started = await recorder.start();
    if (started case Err(error: final e)) return _fail(e);
    _go(DictationStep.recording);
  }

  Future<void> stop() async {
    if (step != DictationStep.recording) return;
    _go(DictationStep.processing);
    final stopped = await recorder.stop();
    final String audioPath;
    switch (stopped) {
      case Err(error: final e):
        return _fail(e);
      case Ok(:final value):
        audioPath = value;
    }
    final result = await dictateAndExtract(careRecipientId: careRecipientId, audioPath: audioPath);
    switch (result) {
      case Err(error: final e):
        _fail(e);
      case Ok(:final value):
        dictation = value;
        _go(DictationStep.done);
    }
  }

  void retry() {
    dictation = null;
    error = null;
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
    // Quitter l'écran en pleine dictée ne doit pas laisser le micro ouvert.
    if (step == DictationStep.recording) recorder.stop();
    super.dispose();
  }
}
