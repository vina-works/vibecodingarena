import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/src/composition.dart';
import 'package:vca_auth/src/domain/entities/profile.dart';
import 'package:vca_auth/src/domain/repositories/auth_repository.dart';
import 'package:vca_auth/src/presentation/auth_controller.dart';
import 'package:vca_shared/vca_shared.dart';

/// Repository minimal : personne n'est connecté, rien d'autre n'est appelé.
class _SignedOutRepository implements AuthRepository {
  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(null);

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) => throw UnimplementedError();

  @override
  Future<Result<void>> signOut() => throw UnimplementedError();

  @override
  Future<Result<void>> requestPasswordReset(String email) =>
      throw UnimplementedError();

  @override
  Future<Result<void>> updatePassword(String newPassword) =>
      throw UnimplementedError();

  @override
  Stream<void> get passwordRecoveryStarted => const Stream<void>.empty();
}

void main() {
  const linkMessage = 'Ce lien a expiré ou a déjà servi. '
      'Redemande-en un avec « Mot de passe oublié ? ».';

  test('un lien en échec affiche son message sur l\'écran de connexion', () async {
    final failures = StreamController<AppError>.broadcast();
    final controller = AuthController(
      AuthUseCases.fromRepository(
        _SignedOutRepository(),
        linkFailed: failures.stream,
      ),
    );
    await controller.init();
    expect(controller.error, isNull);

    var notified = 0;
    controller.addListener(() => notified++);
    failures.add(const AppError(AppErrorCode.unauthenticated, linkMessage));
    await Future<void>.delayed(Duration.zero);

    expect(controller.error, linkMessage);
    expect(controller.profile, isNull);
    expect(controller.recovering, isFalse);
    expect(notified, 1);

    controller.dispose();
    await failures.close();
  });

  test('sans lien en échec, aucune erreur n\'apparaît', () async {
    final controller = AuthController(
      AuthUseCases.fromRepository(_SignedOutRepository()),
    );
    await controller.init();
    await Future<void>.delayed(Duration.zero);

    expect(controller.error, isNull);
    controller.dispose();
  });
}
