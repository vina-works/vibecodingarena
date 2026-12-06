import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/src/domain/phone.dart';
import 'package:vca_auth/src/domain/repositories/phone_repository.dart';
import 'package:vca_auth/src/domain/usecases/read_my_phone.dart';
import 'package:vca_auth/src/domain/usecases/save_my_phone.dart';
import 'package:vca_shared/vca_shared.dart';

String? _value(Result<String?> r) =>
    r.when(ok: (v) => v, err: (e) => fail('erreur inattendue : ${e.message}'));

AppError _error(Result<String?> r) =>
    r.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

class FakePhoneRepository implements PhoneRepository {
  FakePhoneRepository({this.phone});

  String? phone;
  int readCalls = 0;
  int saveCalls = 0;
  String? lastSavedPhone;
  AppError? saveError;

  @override
  Future<Result<String?>> myPhone() async {
    readCalls++;
    return Result.ok(phone);
  }

  @override
  Future<Result<void>> savePhone(String? phone) async {
    saveCalls++;
    lastSavedPhone = phone;
    if (saveError != null) return Result.err(saveError!);
    this.phone = phone;
    return const Result.ok(null);
  }
}

void main() {
  group('ReadMyPhone', () {
    test('délègue et rend le numéro du repository', () async {
      final repo = FakePhoneRepository(phone: '0612345678');
      final read = makeReadMyPhone(repository: repo);

      final res = await read();
      expect(repo.readCalls, 1);
      expect(_value(res), '0612345678');
    });
  });

  group('SaveMyPhone', () {
    test('normalise avant le repository et rend le numéro normalisé', () async {
      final repo = FakePhoneRepository();
      final save = makeSaveMyPhone(repository: repo);

      final res = await save(' 06 12 34 56 78 ');
      expect(repo.saveCalls, 1);
      expect(repo.lastSavedPhone, '0612345678');
      expect(_value(res), '0612345678');
    });

    test('save vide appelle le faux avec null et rend Ok(null)', () async {
      final repo = FakePhoneRepository(phone: '0612345678');
      final save = makeSaveMyPhone(repository: repo);

      final res = await save('');
      expect(repo.saveCalls, 1);
      expect(repo.lastSavedPhone, isNull);
      expect(_value(res), isNull);
    });

    test('save invalide ne touche pas le faux et rend l erreur de validation', () async {
      final repo = FakePhoneRepository();
      final save = makeSaveMyPhone(repository: repo);

      final res = await save('123');
      expect(repo.saveCalls, 0);
      final err = _error(res);
      expect(err.code, AppErrorCode.validation);
      expect(err.message, invalidPhone.message);
    });

    test('une erreur du faux à l enregistrement est rendue telle quelle', () async {
      final repo = FakePhoneRepository();
      const expectedError = AppError(AppErrorCode.unexpected, 'Erreur base');
      repo.saveError = expectedError;
      final save = makeSaveMyPhone(repository: repo);

      final res = await save('0612345678');
      expect(repo.saveCalls, 1);
      expect(_error(res), expectedError);
    });
  });
}
