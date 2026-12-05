import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vibecodingarena/features/auth/domain/entities/profile.dart';
import 'package:vibecodingarena/features/auth/domain/repositories/auth_repository.dart';
import 'package:vibecodingarena/features/auth/domain/usecases/request_password_reset.dart';
import 'package:vibecodingarena/features/auth/domain/usecases/sign_in.dart';
import 'package:vibecodingarena/features/auth/domain/usecases/sign_up.dart';
import 'package:vibecodingarena/features/auth/domain/usecases/update_password.dart';
import 'package:vibecodingarena/shared/access/app_role.dart';
import 'package:vibecodingarena/shared/errors.dart';
import 'package:vibecodingarena/shared/result.dart';

class FakeAuthRepository implements AuthRepository {
  int signInCalls = 0;
  int signUpCalls = 0;
  int resetCalls = 0;
  int updateCalls = 0;
  String? lastResetEmail;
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

  @override
  Future<Result<void>> requestPasswordReset(String email) async {
    resetCalls++;
    lastResetEmail = email;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> updatePassword(String newPassword) async {
    updateCalls++;
    return const Result.ok(null);
  }

  @override
  Stream<void> get passwordRecoveryStarted => const Stream.empty();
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

  group('requestPasswordReset', () {
    test('refuse une adresse invalide sans appeler le repository', () async {
      final repo = FakeAuthRepository();
      final res = await makeRequestPasswordReset(repository: repo)('nope');
      expect(_code(res), AppErrorCode.validation);
      expect(repo.resetCalls, 0);
    });

    test('nettoie l adresse avant de déléguer', () async {
      final repo = FakeAuthRepository();
      final res =
          await makeRequestPasswordReset(repository: repo)('  a@b.fr ');
      expect(res.isOk, isTrue);
      expect(repo.lastResetEmail, 'a@b.fr');
    });
  });

  group('updatePassword', () {
    test('refuse un mot de passe trop court', () async {
      final repo = FakeAuthRepository();
      final res = await makeUpdatePassword(repository: repo)(
        password: 'court',
        confirmation: 'court',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.updateCalls, 0);
    });

    test('refuse une confirmation différente', () async {
      final repo = FakeAuthRepository();
      final res = await makeUpdatePassword(repository: repo)(
        password: 'motdepasse1',
        confirmation: 'motdepasse2',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.updateCalls, 0);
    });

    test('délègue quand tout est valide', () async {
      final repo = FakeAuthRepository();
      final res = await makeUpdatePassword(repository: repo)(
        password: 'motdepasse1',
        confirmation: 'motdepasse1',
      );
      expect(res.isOk, isTrue);
      expect(repo.updateCalls, 1);
    });
  });
}
