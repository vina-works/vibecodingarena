import 'package:flutter_test/flutter_test.dart';
import 'package:vibecodingarena/features/auth/domain/entities/profile.dart';
import 'package:vibecodingarena/features/auth/domain/repositories/auth_repository.dart';
import 'package:vibecodingarena/features/auth/domain/usecases/sign_in.dart';
import 'package:vibecodingarena/features/auth/domain/usecases/sign_up.dart';
import 'package:vibecodingarena/shared/access/app_role.dart';
import 'package:vibecodingarena/shared/errors.dart';
import 'package:vibecodingarena/shared/result.dart';

class FakeAuthRepository implements AuthRepository {
  int signInCalls = 0;
  int signUpCalls = 0;
  String? lastDisplayName;

  static const _profile = Profile(
    id: '1',
    email: 'a@b.fr',
    role: AppRole.user,
  );

  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(_profile);

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    return const Result.ok(_profile);
  }

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    signUpCalls++;
    lastDisplayName = displayName;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> signOut() async => const Result.ok(null);
}

AppErrorCode? _code<T>(Result<T> r) =>
    r.when(ok: (_) => null, err: (e) => e.code);

void main() {
  group('signIn', () {
    test('refuse une adresse invalide sans appeler le repository', () async {
      final repo = FakeAuthRepository();
      final res = await makeSignIn(repository: repo)(
        email: 'pas-un-email',
        password: 'secret123',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.signInCalls, 0);
    });

    test('refuse un mot de passe vide', () async {
      final repo = FakeAuthRepository();
      final res = await makeSignIn(repository: repo)(email: 'a@b.fr', password: '');
      expect(_code(res), AppErrorCode.validation);
      expect(repo.signInCalls, 0);
    });

    test('délègue au repository quand les entrées sont valides', () async {
      final repo = FakeAuthRepository();
      final res = await makeSignIn(repository: repo)(
        email: ' a@b.fr ',
        password: 'secret123',
      );
      expect(res.isOk, isTrue);
      expect(repo.signInCalls, 1);
    });
  });

  group('signUp', () {
    test('refuse un mot de passe trop court', () async {
      final repo = FakeAuthRepository();
      final res = await makeSignUp(repository: repo)(
        email: 'a@b.fr',
        password: 'court',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.signUpCalls, 0);
    });

    test('refuse un pseudo de plus de 60 caractères', () async {
      final repo = FakeAuthRepository();
      final res = await makeSignUp(repository: repo)(
        email: 'a@b.fr',
        password: 'secret1234',
        displayName: 'x' * 61,
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.signUpCalls, 0);
    });

    test('transforme un pseudo vide en null', () async {
      final repo = FakeAuthRepository();
      await makeSignUp(repository: repo)(
        email: 'a@b.fr',
        password: 'secret1234',
        displayName: '   ',
      );
      expect(repo.signUpCalls, 1);
      expect(repo.lastDisplayName, isNull);
    });
  });
}
