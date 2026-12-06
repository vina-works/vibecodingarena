import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

/// Personne n'est connecté et toute connexion échoue.
class _RefusingRepository implements AuthRepository {
  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(null);

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) async => const Result.err(
    AppError(AppErrorCode.unauthenticated, 'E-mail ou mot de passe incorrect.'),
  );

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async => const Result.err(
    AppError(AppErrorCode.validation, 'Adresse e-mail invalide.'),
  );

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

Future<void> _launch(WidgetTester tester) async {
  final controller = AuthController(
    AuthUseCases.fromRepository(_RefusingRepository()),
  );
  await controller.init();
  await tester.pumpWidget(MaterialApp(home: AuthGate(controller: controller)));
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String label) => tester
    .widget<TextField>(find.widgetWithText(TextField, label))
    .controller!
    .text;

void main() {
  testWidgets('après une erreur de connexion, le mot de passe est vidé '
      "mais l'e-mail est gardé", (tester) async {
    await _launch(tester);
    await tester.enterText(find.widgetWithText(TextField, 'E-mail'), 'a@b.fr');
    await tester.enterText(
      find.widgetWithText(TextField, 'Mot de passe'),
      'secret-123',
    );
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.text('E-mail ou mot de passe incorrect.'), findsOneWidget);
    expect(_text(tester, 'Mot de passe'), isEmpty);
    expect(_text(tester, 'E-mail'), 'a@b.fr');
  });

  testWidgets("après une erreur d'inscription, le mot de passe est vidé", (
    tester,
  ) async {
    await _launch(tester);
    await tester.tap(find.text("Pas encore de compte ? S'inscrire"));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'E-mail'), 'mauvais');
    await tester.enterText(
      find.widgetWithText(TextField, 'Mot de passe'),
      'secret-123',
    );
    await tester.tap(find.text("S'inscrire").last);
    await tester.pumpAndSettle();

    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(_text(tester, 'Mot de passe'), isEmpty);
  });

  testWidgets('mot de passe oublié : le message de confirmation apparaît et '
      "l'e-mail est gardé", (tester) async {
    await _launch(tester);
    await tester.tap(find.text('Mot de passe oublié ?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'E-mail'), 'a@b.fr');
    await tester.tap(find.text('Envoyer le lien'));
    await tester.pumpAndSettle();

    expect(find.textContaining("Si un compte existe avec cette adresse"), findsOneWidget);
    expect(_text(tester, 'E-mail'), 'a@b.fr');
  });

  testWidgets("l'inscription affiche une carte et permet d'afficher le mot de passe", (
    tester,
  ) async {
    await _launch(tester);
    await tester.tap(find.text("Pas encore de compte ? S'inscrire"));
    await tester.pumpAndSettle();

    expect(find.byType(Card), findsOneWidget);
    expect(find.text('8 caractères minimum'), findsOneWidget);

    final passwordFinder = find.widgetWithText(TextField, 'Mot de passe');
    expect(tester.widget<TextField>(passwordFinder).obscureText, isTrue);

    await tester.tap(find.byTooltip('Afficher le mot de passe'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(passwordFinder).obscureText, isFalse);

    await tester.tap(find.byTooltip('Masquer le mot de passe'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(passwordFinder).obscureText, isTrue);
  });
}
