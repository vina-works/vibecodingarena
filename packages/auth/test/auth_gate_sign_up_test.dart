import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

/// Personne n'est connecté : l'écran de connexion s'affiche.
class _SignedOutRepository implements AuthRepository {
  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(null);

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) async =>
      const Result.err(AppError(AppErrorCode.unexpected, 'Inutile ici.'));

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async =>
      const Result.ok(null);

  @override
  Future<Result<void>> signOut() async => const Result.ok(null);

  @override
  Future<Result<void>> requestPasswordReset(String email) async =>
      const Result.ok(null);

  @override
  Future<Result<void>> updatePassword(String newPassword) async =>
      const Result.ok(null);

  @override
  Stream<void> get passwordRecoveryStarted => const Stream<void>.empty();
}

Future<void> _launch(WidgetTester tester, {bool? showSignUp}) async {
  final controller =
      AuthController(AuthUseCases.fromRepository(_SignedOutRepository()));
  await controller.init();
  await tester.pumpWidget(
    MaterialApp(
      home: showSignUp == null
          ? AuthGate(controller: controller)
          : AuthGate(controller: controller, showSignUp: showSignUp),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('par défaut, la connexion propose de s\'inscrire', (tester) async {
    await _launch(tester);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text("Pas encore de compte ? S'inscrire"), findsOneWidget);
  });

  testWidgets('sans inscription, la connexion ne propose pas de s\'inscrire',
      (tester) async {
    await _launch(tester, showSignUp: false);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.textContaining("S'inscrire"), findsNothing);
    expect(find.text('Créer un compte'), findsNothing);
  });

  testWidgets('sans inscription, le mot de passe oublié ramène à la connexion',
      (tester) async {
    await _launch(tester, showSignUp: false);
    await tester.tap(find.text('Mot de passe oublié ?'));
    await tester.pumpAndSettle();
    expect(find.text('Mot de passe oublié'), findsOneWidget);
    await tester.tap(find.text('Retour à la connexion'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.textContaining("S'inscrire"), findsNothing);
  });
}
