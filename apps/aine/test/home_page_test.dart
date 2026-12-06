import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/app.dart';
import 'package:vca_aine/home_page.dart';
import 'package:vca_aine/sos/call_platform.dart';
import 'package:vca_aine/sos/place_sos_call.dart';
import 'package:vca_aine/sos/sos_button.dart';
import 'package:vca_aine/sos/sos_contact.dart';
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
  }) async => const Result.ok(null);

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

class _FakeCallPlatform implements CallPlatform {
  _FakeCallPlatform({
    this.hasPermission = false,
    this.permissionGrantedOnRequest = false,
    this.shouldFailWith,
  });

  bool hasPermission;
  bool permissionGrantedOnRequest;
  SosCallException? shouldFailWith;

  /// Posé pour retarder l'appel direct : deux appuis pendant l'attente ne
  /// doivent lancer qu'un appel.
  Completer<void>? gate;

  int hasPermissionCalls = 0;
  int requestPermissionCalls = 0;
  final directCalls = <String>[];
  final dialerCalls = <String>[];

  @override
  Future<bool> hasCallPermission() async {
    hasPermissionCalls++;
    if (shouldFailWith != null) throw shouldFailWith!;
    return hasPermission;
  }

  @override
  Future<bool> requestCallPermission() async {
    requestPermissionCalls++;
    if (shouldFailWith != null) throw shouldFailWith!;
    return permissionGrantedOnRequest;
  }

  @override
  Future<void> placeDirectCall(String number) async {
    if (gate != null) await gate!.future;
    if (shouldFailWith != null) throw shouldFailWith!;
    directCalls.add(number);
  }

  @override
  Future<void> openDialer(String number) async {
    if (shouldFailWith != null) throw shouldFailWith!;
    dialerCalls.add(number);
  }
}

class _FakeSosContactLoader {
  _FakeSosContactLoader(this.result);

  Result<SosContact?> result;
  int calls = 0;

  Future<Result<SosContact?>> call() async {
    calls++;
    return result;
  }
}

const _jeanne = CareRecipient(id: 'proche-1', fullName: 'Jeanne Martin');
const _defaultSosContact =
    SosContact(name: 'Jeanne Martin', phone: '06 12 34 56 78');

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

Future<Result<ElderJournal>> _defaultElderJournalLoader({
  required String careRecipientId,
}) async => Result.ok(
  ElderJournal(
    organizationName: 'EHPAD des Tilleuls',
    entries: [
      JournalEntry(
        id: 'e1',
        careRecipientId: careRecipientId,
        title: 'Atelier poterie',
        content: 'Jeanne a façonné un joli vase ce matin.',
        entryDate: DateTime(2026, 12, 6),
        createdAt: DateTime.utc(2026, 12, 6, 11),
      ),
    ],
  ),
);

Future<_FakeBackend> _launch(
  WidgetTester tester, {
  String? displayName,
  bool signedIn = true,
  _FakeLinkedCareRecipient? linked,
  _FakeGetDailyRecap? recap,
  LoadElderJournal? loadElderJournal,
  SosContact? contact = _defaultSosContact,
  _FakeCallPlatform? platform,
  GetSosContact? getSosContact,
}) async {
  final backend = _FakeBackend(displayName: displayName, signedIn: signedIn);
  final controller = AuthController(AuthUseCases.fromRepository(backend));
  await controller.init();
  final loader = linked ?? _FakeLinkedCareRecipient(const Result.ok(_jeanne));
  final getDailyRecap = recap ?? _FakeGetDailyRecap(Result.ok(_recap()));
  final fake = platform ?? _FakeCallPlatform();
  await tester.pumpWidget(
    App(
      auth: controller,
      getLinkedCareRecipient: loader.call,
      getDailyRecap: getDailyRecap.call,
      speech: _FakeSpeech(),
      loadElderJournal: loadElderJournal ?? _defaultElderJournalLoader,
      getSosContact: getSosContact ?? () async => Result.ok(contact),
      placeSosCall: makePlaceSosCall(platform: fake),
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

void main() {
  testWidgets('la connexion de l\'app Aîné ne propose pas de s\'inscrire', (
    tester,
  ) async {
    await _launch(tester, signedIn: false);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.textContaining("S'inscrire"), findsNothing);
    expect(find.text('Mot de passe oublié ?'), findsOneWidget);
  });

  testWidgets('connectée, la personne aidée est saluée par son nom', (
    tester,
  ) async {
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

  testWidgets('sans fiche liée, une phrase dit de demander à sa famille', (
    tester,
  ) async {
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

  testWidgets('une fiche qui ne se charge pas : message clair et réessai', (
    tester,
  ) async {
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

  testWidgets('pendant le chargement, un indicateur remplace la salutation', (
    tester,
  ) async {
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
        loadElderJournal: _defaultElderJournalLoader,
        getSosContact: () async => const Result.ok(_defaultSosContact),
        placeSosCall: makePlaceSosCall(platform: _FakeCallPlatform()),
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

  testWidgets('la fiche n\'est pas relue à chaque changement du contrôleur', (
    tester,
  ) async {
    final linked = _FakeLinkedCareRecipient(const Result.ok(_jeanne));
    final backend = await _launch(tester, linked: linked);
    backend.signOutFailure = const AppError(
      AppErrorCode.unexpected,
      'Pas de connexion internet.',
    );
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(linked.calls, 1);
  });

  testWidgets('se déconnecter ramène à l\'écran de connexion', (tester) async {
    final backend = await _launch(tester);
    await tester.ensureVisible(find.text('Se déconnecter'));
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(backend.signedIn, isFalse);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Bonjour Jeanne Martin'), findsNothing);
  });

  testWidgets('une déconnexion impossible est expliquée sur l\'accueil', (
    tester,
  ) async {
    const message = 'Pas de connexion internet. Réessaie dans un moment.';
    final backend = await _launch(tester);
    backend.signOutFailure = const AppError(AppErrorCode.unexpected, message);
    await tester.ensureVisible(find.text('Se déconnecter'));
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
    expect(find.text(message), findsOneWidget);
  });

  testWidgets('le texte est agrandi et le bouton de déconnexion est large', (
    tester,
  ) async {
    await _launch(tester);
    final context = tester.element(find.text('Bonjour Jeanne Martin'));
    expect(MediaQuery.textScalerOf(context).scale(10), 10 * minTextScale);
    final button = tester.getSize(find.byType(OutlinedButton));
    expect(button.height, greaterThanOrEqualTo(minTapTarget));
  });

  testWidgets('un réglage système plus grand n\'est pas réduit', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _launch(tester);
    final context = tester.element(find.text('Bonjour Jeanne Martin'));
    expect(MediaQuery.textScalerOf(context).scale(10), 20);
  });


  testWidgets('fiche liée : bouton des nouvelles visible et ouvre l\'écran', (
    tester,
  ) async {
    String? receivedId;
    await _launch(
      tester,
      loadElderJournal: ({required String careRecipientId}) async {
        receivedId = careRecipientId;
        return _defaultElderJournalLoader(careRecipientId: careRecipientId);
      },
    );
    final button = find.text('Les nouvelles');
    expect(button, findsOneWidget);

    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(receivedId, 'proche-1');
    expect(find.text('Les nouvelles'), findsOneWidget);
    expect(find.text('EHPAD des Tilleuls'), findsOneWidget);
    expect(find.text('Atelier poterie'), findsOneWidget);
    expect(
      find.text('Jeanne a façonné un joli vase ce matin.'),
      findsOneWidget,
    );
  });

  testWidgets('sans fiche liée : bouton des nouvelles absent', (tester) async {
    await _launch(
      tester,
      linked: _FakeLinkedCareRecipient(const Result.ok(null)),
    );
    expect(find.text('Les nouvelles'), findsNothing);
  });

  testWidgets('pendant le chargement : bouton des nouvelles absent', (
    tester,
  ) async {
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
        loadElderJournal: _defaultElderJournalLoader,
        getSosContact: () async => const Result.ok(_defaultSosContact),
        placeSosCall: makePlaceSosCall(platform: _FakeCallPlatform()),
      ),
    );
    await tester.pump();
    expect(find.text('Les nouvelles'), findsNothing);

    pending.complete(const Result.ok(_jeanne));
    await tester.pumpAndSettle();
    expect(find.text('Les nouvelles'), findsOneWidget);
  });

  testWidgets('le bouton Appeler est visible, rouge et grand dès l\'accueil',
      (tester) async {
    await _launch(tester);
    expect(find.text('Appeler'), findsOneWidget);
    expect(find.text('Tu appelles Jeanne Martin'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Appeler'),
    );
    final context = tester.element(
      find.widgetWithText(FilledButton, 'Appeler'),
    );
    expect(
      button.style?.backgroundColor?.resolve({}),
      Theme.of(context).colorScheme.error,
    );
    final size = tester.getSize(
      find.widgetWithText(FilledButton, 'Appeler'),
    );
    expect(size.height, greaterThanOrEqualTo(96));
    expect(size.width, greaterThanOrEqualTo(300));
  });

  testWidgets('autorisation accordée, un appui appelle directement',
      (tester) async {
    final fake = _FakeCallPlatform(hasPermission: true);
    await _launch(tester, platform: fake);
    await tester.tap(find.text('Appeler'));
    await tester.pumpAndSettle();
    expect(fake.directCalls, ['0612345678']);
    expect(fake.dialerCalls, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('autorisation refusée, un appui ouvre le clavier prérempli',
      (tester) async {
    final fake = _FakeCallPlatform(
      hasPermission: false,
      permissionGrantedOnRequest: false,
    );
    await _launch(tester, platform: fake);
    await tester.tap(find.text('Appeler'));
    await tester.pumpAndSettle();
    expect(fake.directCalls, isEmpty);
    expect(fake.dialerCalls, ['0612345678']);
  });

  testWidgets('un appel impossible est expliqué', (tester) async {
    const message = "L'appel n'a pas pu se lancer. Compose le 0612345678 à la main.";
    final fake = _FakeCallPlatform(
      hasPermission: true,
      shouldFailWith: const SosCallException("L'appel a échoué."),
    );
    await _launch(tester, platform: fake);
    await tester.tap(find.text('Appeler'));
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
    expect(find.text('Appeler'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Appeler'));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('sans numéro partagé, une phrase invite à demander à sa famille',
      (tester) async {
    final fake = _FakeCallPlatform();
    await _launch(tester, contact: null, platform: fake);
    expect(find.text(sosNoSharedNumberMessage), findsOneWidget);
    expect(find.text('Appeler'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Appeler'));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Appeler'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(fake.directCalls, isEmpty);
    expect(fake.dialerCalls, isEmpty);
  });

  testWidgets('sans fiche liée, la phrase du bouton SOS ne s\'affiche pas',
      (tester) async {
    await _launch(
      tester,
      linked: _FakeLinkedCareRecipient(const Result.ok(null)),
      contact: null,
    );
    expect(find.text(noLinkedCareRecipientMessage), findsOneWidget);
    expect(find.text(sosNoSharedNumberMessage), findsNothing);
    expect(find.text('Appeler'), findsOneWidget);
  });

  testWidgets('le contact SOS qui ne se charge pas est expliqué et se recharge',
      (tester) async {
    const errorMessage =
        "Le numéro de ta famille n'a pas pu se charger. Réessaie.";
    final fake = _FakeCallPlatform(hasPermission: true);
    final sosLoader = _FakeSosContactLoader(
      const Result.err(AppError(AppErrorCode.unexpected, errorMessage)),
    );
    await _launch(
      tester,
      getSosContact: sosLoader.call,
      platform: fake,
    );

    expect(find.text(errorMessage), findsOneWidget);
    var button =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Appeler'));
    expect(button.onPressed, isNull);

    sosLoader.result = const Result.ok(_defaultSosContact);
    await tester.ensureVisible(find.text('Réessayer'));
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    button =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Appeler'));
    expect(button.onPressed, isNotNull);
    expect(find.text(errorMessage), findsNothing);
    expect(find.text('Tu appelles Jeanne Martin'), findsOneWidget);

    await tester.tap(find.text('Appeler'));
    await tester.pumpAndSettle();
    expect(fake.directCalls, ['0612345678']);
  });

  testWidgets('le bouton est déjà là pendant le chargement du contact',
      (tester) async {
    final pending = Completer<Result<SosContact?>>();
    final backend = _FakeBackend();
    final controller = AuthController(AuthUseCases.fromRepository(backend));
    await controller.init();
    final fake = _FakeCallPlatform();
    await tester.pumpWidget(
      App(
        auth: controller,
        getLinkedCareRecipient: () async => const Result.ok(_jeanne),
        getDailyRecap: _FakeGetDailyRecap(Result.ok(_recap())).call,
        speech: _FakeSpeech(),
        loadElderJournal: _defaultElderJournalLoader,
        getSosContact: () => pending.future,
        placeSosCall: makePlaceSosCall(platform: fake),
      ),
    );
    await tester.pump();
    expect(find.text('Appeler'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Appeler'));
    expect(button.onPressed, isNull);

    pending.complete(const Result.ok(_defaultSosContact));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'au retour au premier plan, le contact SOS est relu sans masquer l\'existant',
      (tester) async {
    const contactA = SosContact(name: 'Jeanne', phone: '06 11 11 11 11');
    const contactB = SosContact(name: 'Bernard', phone: '06 22 22 22 22');
    final sosLoader = _FakeSosContactLoader(const Result.ok(contactA));

    await _launch(
      tester,
      getSosContact: sosLoader.call,
    );

    expect(find.text('Tu appelles Jeanne'), findsOneWidget);
    expect(sosLoader.calls, 1);

    sosLoader.result = const Result.ok(contactB);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(sosLoader.calls, 2);
    expect(find.text('Tu appelles Bernard'), findsOneWidget);
  });

  testWidgets(
      'si la relecture au retour au premier plan échoue, l\'ancien contact reste affiché avec l\'erreur',
      (tester) async {
    const contactA = SosContact(name: 'Jeanne', phone: '06 11 11 11 11');
    const errorMessage =
        "Le numéro de ta famille n'a pas pu se charger. Réessaie.";
    final sosLoader = _FakeSosContactLoader(const Result.ok(contactA));

    await _launch(
      tester,
      getSosContact: sosLoader.call,
    );

    expect(find.text('Tu appelles Jeanne'), findsOneWidget);

    sosLoader.result = const Result.err(
      AppError(AppErrorCode.unexpected, errorMessage),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(sosLoader.calls, 2);
    expect(find.text('Tu appelles Jeanne'), findsOneWidget);
    expect(find.text(errorMessage), findsOneWidget);
    final button =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Appeler'));
    expect(button.onPressed, isNotNull);
  });

  testWidgets(
      'libellé long avec grand agrandissement : maxLines 2, ellipse et pas de débordement',
      (tester) async {
    final longName = 'A' * 80;
    final longContact = SosContact(name: longName, phone: '06 12 34 56 78');

    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _launch(tester, contact: longContact);

    expect(tester.takeException(), isNull);
    final textFinder = find.textContaining('Tu appelles');
    expect(textFinder, findsOneWidget);

    final textWidget = tester.widget<Text>(textFinder);
    expect(textWidget.maxLines, 2);
    expect(textWidget.overflow, TextOverflow.ellipsis);
  });

  testWidgets('deux appuis rapides ne lancent qu\'un appel', (tester) async {
    final gate = Completer<void>();
    final fake = _FakeCallPlatform(hasPermission: true);
    await _launch(tester, platform: fake);
    fake.gate = gate;
    await tester.tap(find.text('Appeler'));
    await tester.pump();
    await tester.tap(find.text('Appeler'), warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(fake.directCalls, ['0612345678']);

  });
}
