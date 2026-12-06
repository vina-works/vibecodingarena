import 'package:test/test.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  test('Env expose ocrApiUrl et isOcrConfigured sans clé secrète', () {
    expect(Env.ocrApiUrl, isA<String>());
    expect(Env.isOcrConfigured, Env.ocrApiUrl.isNotEmpty);
  });

  test('Env expose sttApiUrl et isSttConfigured sans clé secrète', () {
    expect(Env.sttApiUrl, isA<String>());
    expect(Env.isSttConfigured, Env.sttApiUrl.isNotEmpty);
  });
}
