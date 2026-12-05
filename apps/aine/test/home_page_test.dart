import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/app.dart';
import 'package:vca_aine/theme.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux backend en mémoire : un compte déjà connecté, sans réseau.
class _FakeBackend implements AuthRepository {
  _FakeBackend({this.displayName});

  final String? displayName;
  bool signedIn = true;

  /// Simule une déconnexion impossible, par exemple sans réseau.
  AppError? signOutFailure;

  @override
  Future<Result<Profile?>> currentProfile() async => Result.ok(
        signedIn
            ? Profile(
                id: 'aine-1',
                email: 'aine@example.test',
                displayName: displayName,
                role: AppRole.user,
              )
            : null,
      );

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
  Future<Result<void>> signOut() async {
    final failure = signOutFailure;
    if (failure != null) return Result.err(failure);
    signedIn = false;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> requestPasswordReset(String email) async =>
      const Result.ok(null);

  @override
  Future<Result<void>> updatePassword(String newPassword) async =>
      const Result.ok(null);

  @override
  Stream<void> get passwordRecoveryStarted => const Stream<void>.empty();
}

Future<_FakeBackend> _launch(WidgetTester tester, {String? displayName}) async {
  final backend = _FakeBackend(displayName: displayName);
  final controller = AuthController(AuthUseCases.fromRepository(backend));
  await controller.init();
  await tester.pumpWidget(App(auth: controller));
  await tester.pumpAndSettle();
  return backend;
}

void main() {
  testWidgets('connectée, la personne aidée est saluée par son pseudo',
      (tester) async {
    await _launch(tester, displayName: 'Mamie Jeanne');
    expect(find.text('Bonjour Mamie Jeanne'), findsOneWidget);
    expect(find.text('Se déconnecter'), findsOneWidget);
  });

  testWidgets('sans pseudo, l\'accueil dit simplement bonjour', (tester) async {
    await _launch(tester);
    expect(find.text('Bonjour'), findsOneWidget);
    expect(find.textContaining('example.test'), findsNothing);
  });

  testWidgets('se déconnecter ramène à l\'écran de connexion', (tester) async {
    final backend = await _launch(tester, displayName: 'Mamie Jeanne');
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(backend.signedIn, isFalse);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Bonjour Mamie Jeanne'), findsNothing);
  });

  testWidgets('une déconnexion impossible est expliquée sur l\'accueil',
      (tester) async {
    const message = 'Pas de connexion internet. Réessaie dans un moment.';
    final backend = await _launch(tester, displayName: 'Mamie Jeanne');
    backend.signOutFailure =
        const AppError(AppErrorCode.unexpected, message);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Mamie Jeanne'), findsOneWidget);
    expect(find.text(message), findsOneWidget);
  });

  testWidgets('le texte est agrandi et le bouton de déconnexion est large',
      (tester) async {
    await _launch(tester, displayName: 'Mamie Jeanne');
    final context = tester.element(find.text('Bonjour Mamie Jeanne'));
    expect(MediaQuery.textScalerOf(context).scale(10), 10 * minTextScale);
    final button = tester.getSize(find.byType(OutlinedButton));
    expect(button.height, greaterThanOrEqualTo(minTapTarget));
  });

  testWidgets('un réglage système plus grand n\'est pas réduit', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _launch(tester, displayName: 'Mamie Jeanne');
    final context = tester.element(find.text('Bonjour Mamie Jeanne'));
    expect(MediaQuery.textScalerOf(context).scale(10), 20);
  });
}
