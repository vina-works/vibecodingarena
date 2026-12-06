import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/src/data/repositories/supabase_phone_repository.dart';
import 'package:vca_auth/src/domain/repositories/phone_repository.dart';
import 'package:vca_auth/src/domain/usecases/get_my_phone.dart';
import 'package:vca_auth/src/domain/usecases/update_my_phone.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakePhoneRepository implements PhoneRepository {
  String? phone;
  AppError? error;
  int updateCalls = 0;

  @override
  Future<Result<String?>> myPhone() async {
    final failure = error;
    return failure == null ? Result.ok(phone) : Result.err(failure);
  }

  @override
  Future<Result<void>> updateMyPhone(String? phone) async {
    updateCalls++;
    final failure = error;
    if (failure != null) return Result.err(failure);
    this.phone = phone;
    return const Result.ok(null);
  }
}

AppError _error<T>(Result<T> r) => r.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

void main() {
  group('makeGetMyPhone', () {
    test('rend le numéro enregistré', () async {
      final repo = FakePhoneRepository()..phone = '0612345678';
      final res = await makeGetMyPhone(repository: repo)();
      expect(res.when(ok: (v) => v, err: (e) => fail(e.message)), '0612345678');
    });

    test('rend null sans numéro', () async {
      final res = await makeGetMyPhone(repository: FakePhoneRepository())();
      expect(res.when(ok: (v) => v, err: (e) => fail(e.message)), isNull);
    });

    test("transmet l'erreur du repository", () async {
      const error = AppError(AppErrorCode.unexpected, "Ton numéro n'a pas pu se charger. Réessaie.");
      final repo = FakePhoneRepository()..error = error;
      expect(_error(await makeGetMyPhone(repository: repo)()).message, error.message);
    });
  });

  group('makeUpdateMyPhone', () {
    final cases = {
      '06 12 34 56 78': '0612345678',
      '06.12.34.56.78': '0612345678',
      '06-12-34-56-78': '0612345678',
      '  +33 6 12 34 56 78  ': '+33612345678',
      '+32470123456': '+32470123456',
      '+33 06 12 34 56 78': '+33612345678',
      '0033 6 12 34 56 78': '+33612345678',
      '00 33 06 12 34 56 78': '+33612345678',
      '+262 06 92 12 34 56': '+262692123456',
      '+590 0690 12 34 56': '+590690123456',
      '+594 0694 12 34 56': '+594694123456',
      '+596 696 12 34 56': '+596696123456',
      '+32 0470 12 34 56': '+32470123456',
      '+32 2 123 45 67': '+3221234567',
      '02 123 45 67': '021234567',
      '+39 06 1234 5678': '+390612345678',
      '+33 (0)6 12 34 56 78': '+33612345678',
      '+32 (0)470 12 34 56': '+32470123456',
      '+41 079 123 45 67': '+41791234567',
      '+41 79 123 45 67': '+41791234567',
      '+44 07911 123456': '+447911123456',
      '+44 7911 123456': '+447911123456',
      '+49 0151 2345 6789': '+4915123456789',
      '+49 151 2345 6789': '+4915123456789',
    };
    cases.forEach((raw, stored) {
      test('enregistre « $raw » sous la forme $stored', () async {
        final repo = FakePhoneRepository();
        final res = await makeUpdateMyPhone(repository: repo)(raw);
        expect(res.isOk, isTrue);
        expect(repo.phone, stored);
      });
    });

    for (final empty in ['', '   ']) {
      test('un champ vide (« $empty ») efface le numéro', () async {
        final repo = FakePhoneRepository()..phone = '0612345678';
        final res = await makeUpdateMyPhone(repository: repo)(empty);
        expect(res.isOk, isTrue);
        expect(repo.updateCalls, 1);
        expect(repo.phone, isNull);
      });
    }

    for (final invalid in [
      '12345',
      '123456',
      '6 12 34 56 78',
      '06 12 34 56',
      '06 12 34 56 78 9',
      '06 12 34 56 78 90 12 34',
      'zéro six',
      '06 12 ab 56 78',
      '0+612345678',
      '++33612345678',
      '+33 6 12 34 56',
      '+33 6 12 34 56 78 9',
      '+262 692 12 34',
      '+32 470 12',
      '+1 234',
      '+44 12345',
      '+06 12 34 56 78',
      '+0 612 345 678',
      '000 33 6 12 34 56 78',
      '+41 079 123 45',
      '+44 07911 1234',
      '+49 0151 2345',
      '+39 (0)6 1234 5678',
      '+33 (06) 12 34 56 78',
    ]) {
      test('refuse « $invalid » sans appeler le repository', () async {
        final repo = FakePhoneRepository();
        final error = _error(await makeUpdateMyPhone(repository: repo)(invalid));
        expect(error.code, AppErrorCode.validation);
        expect(error.message, 'Écris un numéro de téléphone valide, par exemple 06 12 34 56 78 ou +33 6 12 34 56 78.');
        expect(repo.updateCalls, 0);
      });
    }

    test("transmet l'erreur du repository", () async {
      const error = AppError(AppErrorCode.unexpected, "Ton numéro n'a pas pu être enregistré. Réessaie.");
      final repo = FakePhoneRepository()..error = error;
      expect(_error(await makeUpdateMyPhone(repository: repo)('0612345678')).message, error.message);
    });
  });

  group('phoneFromRpc', () {
    test('lit le numéro rendu par my_phone()', () {
      expect(phoneFromRpc(' 0612345678 '), '0612345678');
    });

    test('null ou vide veut dire aucun numéro', () {
      expect(phoneFromRpc(null), isNull);
      expect(phoneFromRpc('   '), isNull);
    });

    test('une réponse inattendue lève une erreur, changée ensuite en message', () {
      expect(() => phoneFromRpc(42), throwsFormatException);
    });
  });
}
