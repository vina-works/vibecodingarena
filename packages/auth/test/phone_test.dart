import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/src/domain/phone.dart';
import 'package:vca_shared/vca_shared.dart';

String? _value(Result<String?> r) =>
    r.when(ok: (v) => v, err: (e) => fail('erreur inattendue : ${e.message}'));

AppError _error(Result<String?> r) =>
    r.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

void main() {
  group('normalizePhone', () {
    test('normalise les numéros avec séparateurs', () {
      expect(_value(normalizePhone('06 12 34 56 78')), '0612345678');
      expect(_value(normalizePhone('06.12.34.56.78')), '0612345678');
      expect(_value(normalizePhone('06-12-34-56-78')), '0612345678');
      expect(_value(normalizePhone(' 0612345678 ')), '0612345678');
      expect(_value(normalizePhone('09 12 34 56 78')), '0912345678');
    });

    test('normalise les préfixes internationaux +33 et 0033', () {
      expect(_value(normalizePhone('+33 6 12 34 56 78')), '0612345678');
      expect(_value(normalizePhone('+33 9 12 34 56 78')), '0912345678');
      expect(_value(normalizePhone('0033612345678')), '0612345678');
    });

    test('une entrée vide ou blanche donne Ok(null)', () {
      expect(_value(normalizePhone('')), isNull);
      expect(_value(normalizePhone('   ')), isNull);
    });

    test('refuse les numéros invalides avec invalidPhone', () {
      for (final input in ['123', '06 12 34', '08 12 34 56 78', 'abcdefghij']) {
        final err = _error(normalizePhone(input));
        expect(err.code, AppErrorCode.validation);
        expect(err.message, invalidPhone.message);
      }
    });
  });
}
