import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/app.dart';
import 'package:vca_aine/home_page.dart';
import 'package:vca_aine/speech.dart';
import 'package:vca_aine/theme.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux backend en mémoire : un compte connecté ou non, sans réseau.
class _FakeBackend implements AuthRepository {
  _FakeBackend({this.displayName, this.signedIn = true});

  final String? displayName;
  bool signedIn;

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

/// Fausse lecture de la fiche liée : rend [result] et compte les appels.
class _FakeLinkedCareRecipient {
  _FakeLinkedCareRecipient(this.result);

  Result<CareRecipient?> result;
  int calls = 0;

  Future<Result<CareRecipient?>> call() async {
    calls++;
    return result;
  }
}

class _FakeGetDailyRecap {
  _FakeGetDailyRecap(this.result);

  Result<DailyRecap> result;
  int calls = 0;
  String? lastCareRecipientId;
  DateTime? lastDay;

  Future<Result<DailyRecap>> call({
    required String careRecipientId,
    required DateTime day,
  }) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    lastDay = day;
    return result;
  }
}

class _FakeSpeech implements SpeechSynthesizer {
  @override
  Future<Result<void>> speak(String text) async => const Result.ok(null);

  @override
  Future<Result<void>> stop() async => const Result.ok(null);
}

const _jeanne = CareRecipient(id: 'proche-1', fullName: 'Jeanne Martin');

DailyRecap _recap() {
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  return DailyRecap(
    careRecipientId: _jeanne.id,
    day: day,
    entries: [
      JournalEntry(
        id: 'entree-1',
        careRecipientId: _jeanne.id,
        content: 'Promenade au jardin',
        mood: 'Contente',
        meal: 'Soupe',
        entryDate: day,
        createdAt: now,
      ),
    ],
  );
}

Future<_FakeBackend> _launch(
  WidgetTester tester, {
  String? displayName,
  bool signedIn = true,
  _FakeLinkedCareRecipient? linked,
  _FakeGetDailyRecap? recap,
}) async {
  final backend = _FakeBackend(displayName: displayName, signedIn: signedIn);
  final controller = AuthController(AuthUseCases.fromRepository(backend));
  await controller.init();
  final loader = linked ?? _FakeLinkedCareRecipient(const Result.ok(_jeanne));
  final getDailyRecap = recap ?? _FakeGetDailyRecap(Result.ok(_recap()));
  await tester.pumpWidget(
    App(
      auth: controller,
      getLinkedCareRecipient: loader.call,
      getDailyRecap: getDailyRecap.call,
      speech: _FakeSpeech(),
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

void main() {
  testWidgets('la connexion de l\'app Aîné ne propose pas de s\'inscrire',
      (tester) async {
    await _launch(tester, signedIn: false);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.textContaining("S'inscrire"), findsNothing);
    expect(find.text('Mot de passe oublié ?'), findsOneWidget);
  });

  testWidgets('connectée, la personne aidée est saluée par son nom',
      (tester) async {
    final recap = _FakeGetDailyRecap(Result.ok(_recap()));
    await _launch(tester, displayName: 'Mamie', recap: recap);
    expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
    expect(find.text('Bonjour Mamie'), findsNothing);
    expect(find.text(noLinkedCareRecipientMessage), findsNothing);
    expect(find.text('Écouter'), findsOneWidget);
    expect(recap.lastCareRecipientId, _jeanne.id);
    expect(recap.lastDay, isNotNull);
    expect(find.text('Se déconnecter'), findsOneWidget);
  });

  testWidgets('sans fiche liée, une phrase dit de demander à sa famille',
      (tester) async {
    await _launch(
      tester,
      displayName: 'Mamie',
      linked: _FakeLinkedCareRecipient(const Result.ok(null)),
    );
    expect(find.text('Bonjour'), findsOneWidget);
    expect(find.text(noLinkedCareRecipientMessage), findsOneWidget);
    expect(find.textContaining('example.test'), findsNothing);
    expect(find.text('Réessayer'), findsNothing);
    expect(find.text('Écouter'), findsNothing);
    expect(find.text('Se déconnecter'), findsOneWidget);
  });

  testWidgets('une fiche qui ne se charge pas : message clair et réessai',
      (tester) async {
    const message = "Ton accueil n'a pas pu se charger. Réessaie.";
    final linked = _FakeLinkedCareRecipient(
      const Result.err(AppError(AppErrorCode.unexpected, message)),
    );
    await _launch(tester, linked: linked);
    expect(find.text(message), findsOneWidget);
    expect(find.text(noLinkedCareRecipientMessage), findsNothing);
    expect(find.text('Écouter'), findsNothing);
    expect(find.text('Se déconnecter'), findsOneWidget);

    linked.result = const Result.ok(_jeanne);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(linked.calls, 2);
    expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
    expect(find.text(message), findsNothing);
    expect(find.text('Réessayer'), findsNothing);
  });

  testWidgets('pendant le chargement, un indicateur remplace la salutation',
      (tester) async {
    final pending = Completer<Result<CareRecipient?>>();
    final backend = _FakeBackend();
    final controller = AuthController(AuthUseCases.fromRepository(backend));
    await controller.init();
    await tester.pumpWidget(
      App(
        auth: controller,
        getLinkedCareRecipient: () => pending.future,
        getDailyRecap: _FakeGetDailyRecap(Result.ok(_recap())).call,
        speech: _FakeSpeech(),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Bonjour'), findsNothing);
    expect(find.text('Se déconnecter'), findsOneWidget);

    pending.complete(const Result.ok(_jeanne));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
  });

  testWidgets('la fiche n\'est pas relue à chaque changement du contrôleur',
      (tester) async {
    final linked = _FakeLinkedCareRecipient(const Result.ok(_jeanne));
    final backend = await _launch(tester, linked: linked);
    backend.signOutFailure =
        const AppError(AppErrorCode.unexpected, 'Pas de connexion internet.');
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(linked.calls, 1);
  });

  testWidgets('se déconnecter ramène à l\'écran de connexion', (tester) async {
    final backend = await _launch(tester);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(backend.signedIn, isFalse);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Bonjour Jeanne Martin'), findsNothing);
  });

  testWidgets('une déconnexion impossible est expliquée sur l\'accueil',
      (tester) async {
    const message = 'Pas de connexion internet. Réessaie dans un moment.';
    final backend = await _launch(tester);
    backend.signOutFailure =
        const AppError(AppErrorCode.unexpected, message);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
    expect(find.text(message), findsOneWidget);
  });

  testWidgets('le texte est agrandi et le bouton de déconnexion est large',
      (tester) async {
    await _launch(tester);
    final context = tester.element(find.text('Bonjour Jeanne Martin'));
    expect(MediaQuery.textScalerOf(context).scale(10), 10 * minTextScale);
    final button = tester.getSize(find.byType(OutlinedButton));
    expect(button.height, greaterThanOrEqualTo(minTapTarget));
  });

  testWidgets('un réglage système plus grand n\'est pas réduit', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _launch(tester);
    final context = tester.element(find.text('Bonjour Jeanne Martin'));
    expect(MediaQuery.textScalerOf(context).scale(10), 20);
  });
}
