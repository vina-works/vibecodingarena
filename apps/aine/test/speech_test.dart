import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/speech.dart';

/// Faux moteur TTS : reproduit les valeurs de retour 1 (succès) et 0 (échec)
/// de `flutter_tts`, sans aucun canal de plateforme.
class _FakeTts extends FlutterTts {
  _FakeTts({this.languageResult = 1, this.speakResult = 1});

  final int languageResult;
  final int speakResult;
  int speakCalls = 0;

  @override
  Future<dynamic> setLanguage(String language) async => languageResult;

  @override
  Future<dynamic> setSpeechRate(double rate) async => 1;

  @override
  Future<dynamic> setVolume(double volume) async => 1;

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    speakCalls++;
    return speakResult;
  }

  @override
  Future<dynamic> stop() async => 1;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("l'erreur de lecture s'adresse à la personne aidée au vouvoiement", () {
    expect(speechError.message, "Je n'ai pas pu lire le récap. Réessayez.");
  });

  test('une langue indisponible rend une erreur sans rien prononcer', () async {
    final tts = _FakeTts(languageResult: 0);
    final synthesizer = FlutterTtsSpeechSynthesizer(tts: tts);

    final result = await synthesizer.speak('Bonjour');

    expect(result.isOk, isFalse);
    result.when(
      ok: (_) => fail('la synthèse aurait dû échouer'),
      err: (error) => expect(error.message, speechError.message),
    );
    expect(tts.speakCalls, 0);
  });

  test('un moteur qui refuse de parler rend une erreur', () async {
    final tts = _FakeTts(speakResult: 0);
    final synthesizer = FlutterTtsSpeechSynthesizer(tts: tts);

    final result = await synthesizer.speak('Bonjour');

    expect(result.isOk, isFalse);
    result.when(
      ok: (_) => fail('la synthèse aurait dû échouer'),
      err: (error) => expect(error.message, speechError.message),
    );
    expect(tts.speakCalls, 1);
  });

  test('un moteur qui accepte la lecture rend un succès', () async {
    final tts = _FakeTts();
    final synthesizer = FlutterTtsSpeechSynthesizer(tts: tts);

    final result = await synthesizer.speak('Bonjour');

    expect(result.isOk, isTrue);
    expect(tts.speakCalls, 1);
  });
}
