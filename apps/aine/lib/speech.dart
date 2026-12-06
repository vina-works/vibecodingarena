import 'package:flutter_tts/flutter_tts.dart';
import 'package:vca_shared/vca_shared.dart';

const speechError = AppError(
  AppErrorCode.unexpected,
  "Je n'ai pas pu lire le récap. Réessayez.",
);

abstract interface class SpeechSynthesizer {
  /// Prononce [text] et rend la main à la fin de la lecture.
  Future<Result<void>> speak(String text);

  /// Interrompt la lecture en cours.
  Future<Result<void>> stop();
}

class FlutterTtsSpeechSynthesizer implements SpeechSynthesizer {
  FlutterTtsSpeechSynthesizer({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _configured = false;

  Future<bool> _configure() async {
    if (_configured) return true;
    final language = await _tts.setLanguage('fr-FR');
    if (language != 1) return false;
    await _tts.setSpeechRate(0.45);
    await _tts.setVolume(1);
    await _tts.awaitSpeakCompletion(true);
    _configured = true;
    return true;
  }

  @override
  Future<Result<void>> speak(String text) async {
    try {
      if (!await _configure()) return const Result.err(speechError);
      final spoken = await _tts.speak(text);
      if (spoken != 1) return const Result.err(speechError);
      return const Result.ok(null);
    } catch (_) {
      return const Result.err(speechError);
    }
  }

  @override
  Future<Result<void>> stop() async {
    try {
      await _tts.stop();
      return const Result.ok(null);
    } catch (_) {
      return const Result.err(speechError);
    }
  }
}
