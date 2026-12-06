import 'package:test/test.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  test('Env expose ocrApiUrl, ocrApiKey et isOcrConfigured', () {
    expect(Env.ocrApiUrl, isA<String>());
    expect(Env.ocrApiKey, isA<String>());
    expect(
      Env.isOcrConfigured,
      Env.ocrApiUrl.isNotEmpty && Env.ocrApiKey.isNotEmpty,
    );
  });

  test('Env expose sttApiUrl, sttApiKey et isSttConfigured', () {
    expect(Env.sttApiUrl, isA<String>());
    expect(Env.sttApiKey, isA<String>());
    expect(
      Env.isSttConfigured,
      Env.sttApiUrl.isNotEmpty && Env.sttApiKey.isNotEmpty,
    );
  });
}
