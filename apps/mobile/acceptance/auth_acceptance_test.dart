import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_mobile/app.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux backend en mémoire : mêmes règles visibles que Supabase pour l'utilisateur.
class _FakeBackend implements AuthRepository {
  final accounts = <String, String>{'alice@example.test': 'motdepasse1'};
  final recoveryLinks = StreamController<void>.broadcast();
  String? current;
  final resetRequests = <String>[];

  Profile _profile(String email) => Profile(
        id: email,
        email: email,
        displayName: 'Alice',
        role: AppRole.user,
      );

  @override
  Future<Result<Profile?>> currentProfile() async =>
      Result.ok(current == null ? null : _profile(current!));

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) async {
    if (accounts[email] != password) {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          'E-mail ou mot de passe incorrect.',
        ),
      );
    }
    current = email;
    return Result.ok(_profile(email));
  }

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    accounts[email] = password;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> signOut() async {
    current = null;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> requestPasswordReset(String email) async {
    resetRequests.add(email);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> updatePassword(String newPassword) async {
    accounts['alice@example.test'] = newPassword;
    current = 'alice@example.test';
    return const Result.ok(null);
  }

  @override
  Stream<void> get passwordRecoveryStarted => recoveryLinks.stream;

  Future<void> dispose() => recoveryLinks.close();
}

Future<(_FakeBackend, AuthController)> _launch(
  WidgetTester tester, {
  Stream<AppError> linkFailed = const Stream<AppError>.empty(),
}) async {
  final backend = _FakeBackend();
  addTearDown(backend.dispose);
  final controller = AuthController(
    AuthUseCases.fromRepository(backend, linkFailed: linkFailed),
  );
  await controller.init();
  await tester.pumpWidget(App(auth: controller));
  await tester.pumpAndSettle();
  return (backend, controller);
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(find.widgetWithText(TextField, label), text);
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('je me connecte avec les bons identifiants et j\'arrive sur l\'accueil',
      (tester) async {
    await _launch(tester);
    await _type(tester, 'E-mail', 'alice@example.test');
    await _type(tester, 'Mot de passe', 'motdepasse1');
    await _tap(tester, 'Se connecter');
    expect(find.textContaining('Bienvenue Alice'), findsOneWidget);
  });

  testWidgets('un mauvais mot de passe affiche une erreur et me laisse sur la connexion',
      (tester) async {
    await _launch(tester);
    await _type(tester, 'E-mail', 'alice@example.test');
    await _type(tester, 'Mot de passe', 'faux-mot-de-passe');
    await _tap(tester, 'Se connecter');
    expect(find.text('E-mail ou mot de passe incorrect.'), findsOneWidget);
    expect(find.text('Connexion'), findsOneWidget);
  });

  testWidgets('une adresse invalide est refusée avant tout envoi', (tester) async {
    await _launch(tester);
    await _type(tester, 'E-mail', 'pas-un-email');
    await _type(tester, 'Mot de passe', 'motdepasse1');
    await _tap(tester, 'Se connecter');
    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
  });

  testWidgets('une inscription avec un mot de passe trop court est refusée',
      (tester) async {
    await _launch(tester);
    await _tap(tester, "Pas encore de compte ? S'inscrire");
    await _type(tester, 'E-mail', 'bob@example.test');
    await _type(tester, 'Mot de passe', 'court');
    await _tap(tester, "S'inscrire");
    expect(
      find.text('Le mot de passe doit faire au moins 8 caractères.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'mot de passe oublié : même message pour une adresse connue ou inconnue',
      (tester) async {
    final (backend, _) = await _launch(tester);
    await _tap(tester, 'Mot de passe oublié ?');
    expect(find.text('Mot de passe oublié'), findsOneWidget);

    const confirmation = "Si un compte existe avec cette adresse, un e-mail "
        "vient d'être envoyé avec un lien pour choisir un nouveau mot de passe.";

    await _type(tester, 'E-mail', 'alice@example.test');
    await _tap(tester, 'Envoyer le lien');
    expect(find.text(confirmation), findsOneWidget);

    await _type(tester, 'E-mail', 'inconnu@example.test');
    await _tap(tester, 'Envoyer le lien');
    expect(find.text(confirmation), findsOneWidget);
    expect(backend.resetRequests, hasLength(2));
  });

  testWidgets(
      'après le lien de récupération, je choisis un nouveau mot de passe et j\'arrive connecté',
      (tester) async {
    final (backend, _) = await _launch(tester);
    backend.recoveryLinks.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Nouveau mot de passe'), findsWidgets);

    await _type(tester, 'Nouveau mot de passe', 'nouveau-mdp-123');
    await _type(tester, 'Confirmation', 'autre-chose-456');
    await _tap(tester, 'Enregistrer');
    expect(
      find.text('Les deux mots de passe ne sont pas identiques.'),
      findsOneWidget,
    );

    await _type(tester, 'Confirmation', 'nouveau-mdp-123');
    await _tap(tester, 'Enregistrer');
    expect(find.textContaining('Bienvenue Alice'), findsOneWidget);
    expect(backend.accounts['alice@example.test'], 'nouveau-mdp-123');
  });

  testWidgets(
      'un lien de récupération expiré m\'explique quoi faire, puis je redemande un lien',
      (tester) async {
    const message = 'Ce lien a expiré ou a déjà servi. '
        'Redemande-en un avec « Mot de passe oublié ? ».';
    final failures = StreamController<AppError>.broadcast();
    final (backend, _) = await _launch(tester, linkFailed: failures.stream);

    failures.add(const AppError(AppErrorCode.unauthenticated, message));
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text(message), findsOneWidget);

    await _tap(tester, 'Mot de passe oublié ?');
    expect(find.text(message), findsNothing);
    expect(find.text('Mot de passe oublié'), findsOneWidget);

    await _type(tester, 'E-mail', 'alice@example.test');
    await _tap(tester, 'Envoyer le lien');
    expect(backend.resetRequests, ['alice@example.test']);
    await failures.close();
  });

  testWidgets('je me déconnecte et je reviens sur la connexion', (tester) async {
    await _launch(tester);
    await _type(tester, 'E-mail', 'alice@example.test');
    await _type(tester, 'Mot de passe', 'motdepasse1');
    await _tap(tester, 'Se connecter');
    await tester.tap(find.byTooltip('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsOneWidget);
  });
}
