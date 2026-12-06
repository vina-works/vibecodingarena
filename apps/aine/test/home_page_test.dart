import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_aine/app.dart';
import 'package:vca_aine/document_picker.dart';
import 'package:vca_aine/home_page.dart';
import 'package:vca_aine/sos/call_platform.dart';
import 'package:vca_aine/sos/place_sos_call.dart';
import 'package:vca_aine/sos/sos_button.dart';
import 'package:vca_aine/sos/sos_contact.dart';
import 'package:vca_aine/speech.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_recap/vca_recap.dart';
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

/// Faux ProposalRepository en mémoire.
class _FakeProposalRepository implements ProposalRepository {
  _FakeProposalRepository({this.pendingResult = const Result.ok(null)});

  Result<ActivityProposal?> pendingResult;
  AppError? answerFailure;
  int pendingCalls = 0;
  int answerCalls = 0;
  String? lastRegistrationId;
  bool? lastAccepted;

  @override
  Future<Result<ActivityProposal?>> pendingProposal({
    required String careRecipientId,
  }) async {
    pendingCalls++;
    return pendingResult;
  }

  @override
  Future<Result<ActivityProposal>> answerProposal({
    required String registrationId,
    required bool accepted,
  }) async {
    answerCalls++;
    lastRegistrationId = registrationId;
    lastAccepted = accepted;
    final failure = answerFailure;
    if (failure != null) return Result.err(failure);

    final proposal = pendingResult.when(ok: (p) => p, err: (_) => null);
    return Result.ok(
      ActivityProposal(
        registrationId: registrationId,
        activityTitle: proposal?.activityTitle ?? 'Activité',
        startsAt: proposal?.startsAt ?? DateTime(2026, 12, 10, 14),
        endsAt: proposal?.endsAt ?? DateTime(2026, 12, 10, 16),
        location: proposal?.location ?? '',
        status: accepted
            ? RegistrationStatus.acceptee
            : RegistrationStatus.refusee,
      ),
    );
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
const _defaultSosContact = SosContact(
  name: 'Jeanne Martin',
  phone: '06 12 34 56 78',
);

/// Faux Carnets du mois : une liste, des adresses signées, l'ouverture du PDF.
class _FakeRecaps {
  _FakeRecaps({this.items = const []});

  List<MonthlyRecap> items;
  final listedIds = <String>[];
  final openedUrls = <String>[];

  Future<Result<List<MonthlyRecap>>> list({
    required String careRecipientId,
  }) async {
    listedIds.add(careRecipientId);
    return Result.ok(items);
  }

  Future<Result<String>> url({required String storagePath}) async =>
      Result.ok('https://signed.example.test/$storagePath');

  Future<bool> open(String url) async {
    openedUrls.add(url);
    return true;
  }
}

Future<Result<List<MonthlyRecap>>> _noRecaps({
  required String careRecipientId,
}) async => const Result.ok([]);

Future<Result<String>> _noDownloadUrl({required String storagePath}) async =>
    const Result.err(AppError(AppErrorCode.unexpected, 'Inutile ici.'));

MonthlyRecap _monthlyRecap(String periodMonth, {String? careRecipientId}) =>
    MonthlyRecap(
      id: 'recap-$periodMonth',
      careRecipientId: careRecipientId ?? _jeanne.id,
      periodMonth: periodMonth,
      storagePath: '${careRecipientId ?? _jeanne.id}/$periodMonth.pdf',
      title: 'Carnet $periodMonth',
      summaryStats: const RecapSummaryStats(),
      generatedAt: DateTime.utc(2026, 12, 1),
    );

final _sampleProposal = ActivityProposal(
  registrationId: 'reg-42',
  activityTitle: 'Gym douce',
  startsAt: DateTime(2026, 12, 10, 10, 0),
  endsAt: DateTime(2026, 12, 10, 11, 30),
  location: 'Foyer rural',
  status: RegistrationStatus.proposee,
);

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
        content: 'Jeanne a façonné un joli vase ce matin.',
        entryDate: DateTime(2026, 12, 6),
        createdAt: DateTime.utc(2026, 12, 6, 11),
      ),
    ],
  ),
);

/// Écran de 800 x 800 : avec un message d'erreur en plus du SOS, des nouvelles
/// et de la proposition, le 800 x 600 par défaut ne laisse plus de place au
/// bouton Se déconnecter. Les tests à 320 x 568 couvrent le cas serré.
void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<_FakeBackend> _launch(
  WidgetTester tester, {
  String? displayName,
  bool signedIn = true,
  _FakeLinkedCareRecipient? linked,
  _FakeProposalRepository? proposalRepo,
  _FakeGetDailyRecap? recap,
  LoadElderJournal? loadElderJournal,
  SosContact? contact = _defaultSosContact,
  _FakeCallPlatform? platform,
  GetSosContact? getSosContact,
  ExtractTextFromImage? extractDocumentText,
  PickDocumentImage? pickDocument,
  _FakeRecaps? recaps,
}) async {
  final backend = _FakeBackend(displayName: displayName, signedIn: signedIn);
  final controller = AuthController(AuthUseCases.fromRepository(backend));
  await controller.init();
  final loader = linked ?? _FakeLinkedCareRecipient(const Result.ok(_jeanne));
  final repo = proposalRepo ?? _FakeProposalRepository();
  final getDailyRecap = recap ?? _FakeGetDailyRecap(Result.ok(_recap()));
  final proposalUseCases = ProposalUseCases.fromRepository(repo);
  final fake = platform ?? _FakeCallPlatform();
  final fakeRecaps = recaps ?? _FakeRecaps();
  await tester.pumpWidget(
    App(
      auth: controller,
      getLinkedCareRecipient: loader.call,
      getDailyRecap: getDailyRecap.call,
      speech: _FakeSpeech(),
      loadProposal: proposalUseCases.loadProposal,
      answerProposal: proposalUseCases.answerProposal,
      loadElderJournal: loadElderJournal ?? _defaultElderJournalLoader,
      getSosContact: getSosContact ?? () async => Result.ok(contact),
      placeSosCall: makePlaceSosCall(platform: fake),
      listMonthlyRecaps: fakeRecaps.list,
      getRecapDownloadUrl: fakeRecaps.url,
      openPdf: fakeRecaps.open,
      extractDocumentText: extractDocumentText,
      pickDocument: pickDocument,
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
    // Le message du repository est écrit pour les aidants (tutoiement) : l'app
    // Aîné affiche sa propre phrase, au vouvoiement.
    const packageMessage = "Ton accueil n'a pas pu se charger. Réessaie.";
    const message = "Votre accueil n'a pas pu se charger. Réessayez.";
    final linked = _FakeLinkedCareRecipient(
      const Result.err(AppError(AppErrorCode.unexpected, packageMessage)),
    );
    await _launch(tester, linked: linked);
    expect(find.text(message), findsOneWidget);
    expect(find.text(packageMessage), findsNothing);
    expect(find.text(noLinkedCareRecipientMessage), findsNothing);
    expect(find.text('Se déconnecter'), findsOneWidget);

    linked.result = const Result.ok(_jeanne);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(linked.calls, 2);
    expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
    expect(find.text(message), findsNothing);
    expect(find.text('Réessayer'), findsNothing);
  });

  testWidgets('une session expirée est dite au vouvoiement sur l\'accueil', (
    tester,
  ) async {
    const packageMessage = 'Ta session a expiré. Reconnecte-toi.';
    final linked = _FakeLinkedCareRecipient(
      const Result.err(AppError(AppErrorCode.unauthenticated, packageMessage)),
    );
    await _launch(tester, linked: linked);
    expect(
      find.text('Votre session a expiré. Reconnectez-vous.'),
      findsOneWidget,
    );
    expect(find.text(packageMessage), findsNothing);
  });

  test('les phrases fixes de l\'accueil sont au vouvoiement', () {
    expect(
      noLinkedCareRecipientMessage,
      "Votre compte n'est pas encore prêt. Demandez à votre famille de le "
      'relier depuis son application.',
    );
    expect(
      sosNoSharedNumberMessage,
      "Votre aidant principal n'a pas partagé son numéro. Demandez à votre "
      'famille de le faire depuis son application.',
    );
  });

  testWidgets('pendant le chargement, un indicateur remplace la salutation', (
    tester,
  ) async {
    final pending = Completer<Result<CareRecipient?>>();
    final backend = _FakeBackend();
    final controller = AuthController(AuthUseCases.fromRepository(backend));
    await controller.init();
    final repo = _FakeProposalRepository();
    final proposalUseCases = ProposalUseCases.fromRepository(repo);
    await tester.pumpWidget(
      App(
        auth: controller,
        getLinkedCareRecipient: () => pending.future,
        getDailyRecap: _FakeGetDailyRecap(Result.ok(_recap())).call,
        speech: _FakeSpeech(),
        loadProposal: proposalUseCases.loadProposal,
        answerProposal: proposalUseCases.answerProposal,
        loadElderJournal: _defaultElderJournalLoader,
        getSosContact: () async => const Result.ok(_defaultSosContact),
        placeSosCall: makePlaceSosCall(platform: _FakeCallPlatform()),
        listMonthlyRecaps: _noRecaps,
        getRecapDownloadUrl: _noDownloadUrl,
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
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(backend.signedIn, isFalse);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Bonjour Jeanne Martin'), findsNothing);
  });

  testWidgets('une déconnexion impossible est expliquée sur l\'accueil', (
    tester,
  ) async {
    // Le message d'auth est écrit pour les aidants (tutoiement) : l'accueil
    // affiche sa propre phrase, au vouvoiement.
    const packageMessage = 'Une erreur est survenue, réessaie.';
    final backend = await _launch(tester);
    backend.signOutFailure = const AppError(
      AppErrorCode.unexpected,
      packageMessage,
    );
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
    expect(
      find.text("La déconnexion n'a pas abouti. Réessayez."),
      findsOneWidget,
    );
    expect(find.text(packageMessage), findsNothing);
  });

  testWidgets(
    'thème Simone senior : texte de 26 px, bouton de déconnexion de 84 px',
    (tester) async {
      await _launch(tester);
      final context = tester.element(find.text('Bonjour Jeanne Martin'));
      final theme = Theme.of(context);
      expect(theme.colorScheme, simoneClair);
      expect(theme.extension<SimoneCouleurs>(), SimoneCouleurs.clair);
      expect(theme.textTheme.bodyLarge?.fontSize, SimoneTaille.senior.corps);
      final button = tester.getSize(find.byType(OutlinedButton));
      expect(button.height, greaterThanOrEqualTo(SimoneTaille.senior.cible));
    },
  );

  testWidgets('le téléphone en mode sombre donne le thème Simone sombre', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await _launch(tester);
    final context = tester.element(find.text('Bonjour Jeanne Martin'));
    expect(Theme.of(context).colorScheme, simoneSombre);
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

  testWidgets(
    'une proposition en attente affiche titre, créneau et deux boutons Oui / Non',
    (tester) async {
      final repo = _FakeProposalRepository(
        pendingResult: Result.ok(_sampleProposal),
      );
      await _launch(tester, proposalRepo: repo);

      expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
      expect(find.text('Gym douce'), findsOneWidget);
      expect(find.textContaining('10/12/2026'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Oui'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Non'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ListView), findsNothing);
    },
  );

  testWidgets(
    'Oui enregistre accepted: true une seule fois et confirme la participation',
    (tester) async {
      final repo = _FakeProposalRepository(
        pendingResult: Result.ok(_sampleProposal),
      );
      await _launch(tester, proposalRepo: repo);

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Oui'));
      await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
      await tester.pumpAndSettle();

      expect(repo.answerCalls, 1);
      expect(repo.lastAccepted, isTrue);
      expect(
        find.text("C'est noté. Vous participerez à Gym douce."),
        findsOneWidget,
      );
    },
  );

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
    expect(find.text('Nouvelle du 6 décembre 2026'), findsOneWidget);
    expect(
      find.text('Jeanne a façonné un joli vase ce matin.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Non enregistre accepted: false et confirme le refus de participation',
    (tester) async {
      final repo = _FakeProposalRepository(
        pendingResult: Result.ok(_sampleProposal),
      );
      await _launch(tester, proposalRepo: repo);

      await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Non'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Non'));
      await tester.pumpAndSettle();

      expect(repo.answerCalls, 1);
      expect(repo.lastAccepted, isFalse);
      expect(
        find.text("C'est noté. Vous ne participerez pas à Gym douce."),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'un échec d\'enregistrement affiche le message et laisse les deux boutons actifs',
    (tester) async {
      _tallScreen(tester);
      final repo =
          _FakeProposalRepository(pendingResult: Result.ok(_sampleProposal))
            ..answerFailure = const AppError(
              AppErrorCode.unexpected,
              "Votre réponse n'a pas pu être enregistrée. Réessayez.",
            );
      await _launch(tester, proposalRepo: repo);

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Oui'));
      await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
      await tester.pumpAndSettle();

      expect(
        find.text("Votre réponse n'a pas pu être enregistrée. Réessayez."),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Oui'))
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Non'))
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'sans proposition, phrase d\'attente affichée et salutation visible',
    (tester) async {
      final repo = _FakeProposalRepository(
        pendingResult: const Result.ok(null),
      );
      await _launch(tester, proposalRepo: repo);

      expect(find.text('Bonjour Jeanne Martin'), findsOneWidget);
      expect(
        find.text('Aucune activité proposée pour le moment.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Oui'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Non'), findsNothing);
    },
  );

  testWidgets(
    'le bouton Se déconnecter reste présent et fonctionne quand une proposition est affichée',
    (tester) async {
      final repo = _FakeProposalRepository(
        pendingResult: Result.ok(_sampleProposal),
      );
      final backend = await _launch(tester, proposalRepo: repo);

      expect(find.text('Gym douce'), findsOneWidget);
      expect(find.text('Se déconnecter'), findsOneWidget);

      await tester.tap(find.text('Se déconnecter'));
      await tester.pumpAndSettle();

      expect(backend.signedIn, isFalse);
      expect(find.text('Connexion'), findsOneWidget);
    },
  );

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
        loadProposal: ProposalUseCases.fromRepository(
          _FakeProposalRepository(),
        ).loadProposal,
        answerProposal: ProposalUseCases.fromRepository(
          _FakeProposalRepository(),
        ).answerProposal,
        loadElderJournal: _defaultElderJournalLoader,
        getSosContact: () async => const Result.ok(_defaultSosContact),
        placeSosCall: makePlaceSosCall(platform: _FakeCallPlatform()),
        listMonthlyRecaps: _noRecaps,
        getRecapDownloadUrl: _noDownloadUrl,
      ),
    );
    await tester.pump();
    expect(find.text('Les nouvelles'), findsNothing);

    pending.complete(const Result.ok(_jeanne));
    await tester.pumpAndSettle();
    expect(find.text('Les nouvelles'), findsOneWidget);
  });

  testWidgets(
    'sur un petit écran, le SOS reste en bas et visible, le reste défile',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _launch(tester);

      final sos = tester.getRect(find.widgetWithText(FilledButton, 'Appeler'));
      expect(sos.top, greaterThanOrEqualTo(0));
      expect(sos.bottom, lessThanOrEqualTo(568));
      // Le récap est dans la zone qui défile : il se rejoint en faisant défiler.
      expect(find.byType(SingleChildScrollView), findsWidgets);
      await tester.ensureVisible(find.text('Écouter'));
      await tester.pump();
      final sosAfter = tester.getRect(
        find.widgetWithText(FilledButton, 'Appeler'),
      );
      expect(sosAfter, sos);
    },
  );

  testWidgets("fiche liée : le dernier Carnet du mois s'ouvre en un appui", (
    tester,
  ) async {
    final recaps = _FakeRecaps(
      items: [_monthlyRecap('2026-10'), _monthlyRecap('2026-11')],
    );
    await _launch(tester, recaps: recaps);

    expect(recaps.listedIds, [_jeanne.id]);
    expect(find.text('Votre carnet du mois'), findsOneWidget);
    expect(find.text('novembre 2026'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Ouvrir mon carnet');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(recaps.openedUrls, [
      'https://signed.example.test/proche-1/2026-11.pdf',
    ]);
  });

  testWidgets("sans fiche liée : aucun Carnet du mois n'est demandé", (
    tester,
  ) async {
    final recaps = _FakeRecaps(items: [_monthlyRecap('2026-11')]);
    await _launch(
      tester,
      linked: _FakeLinkedCareRecipient(const Result.ok(null)),
      recaps: recaps,
    );

    expect(recaps.listedIds, isEmpty);
    expect(find.text('Votre carnet du mois'), findsNothing);
  });

  testWidgets("sans carnet encore, l'accueil l'annonce en une phrase", (
    tester,
  ) async {
    await _launch(tester);

    expect(
      find.text('Votre premier carnet arrivera au début du mois prochain.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'petit écran avec un carnet : le SOS reste en bas et visible, le carnet se rejoint',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _launch(
        tester,
        recaps: _FakeRecaps(items: [_monthlyRecap('2026-11')]),
      );

      final sos = tester.getRect(find.widgetWithText(FilledButton, 'Appeler'));
      expect(sos.bottom, lessThanOrEqualTo(568));
      final open = find.widgetWithText(FilledButton, 'Ouvrir mon carnet');
      await tester.ensureVisible(open);
      await tester.pump();
      expect(tester.getRect(open).bottom, lessThanOrEqualTo(sos.top));
      expect(tester.getRect(find.widgetWithText(FilledButton, 'Appeler')), sos);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sans service de lecture configuré, aucun bouton de lecture', (
    tester,
  ) async {
    await _launch(tester);
    expect(find.text('Lire un document'), findsNothing);
  });

  testWidgets('service configuré : Lire un document mène à la lecture', (
    tester,
  ) async {
    await _launch(
      tester,
      extractDocumentText: (_) async =>
          const Result.ok(OcrResult(text: 'Repas du jeudi : pot-au-feu')),
      pickDocument: (_) async => const OcrImageInput(
        bytes: [1],
        fileName: 'menu.jpg',
        contentType: 'image/jpeg',
      ),
    );
    await tester.ensureVisible(find.text('Lire un document'));
    await tester.tap(find.text('Lire un document'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prendre une photo'));
    await tester.pumpAndSettle();
    expect(find.text('Repas du jeudi : pot-au-feu'), findsOneWidget);
  });

  testWidgets(
    'petit écran avec lecture de document : le SOS reste en bas et visible',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _launch(
        tester,
        extractDocumentText: (_) async => const Result.ok(OcrResult(text: 'x')),
        pickDocument: (_) async => null,
      );

      final sos = tester.getRect(find.widgetWithText(FilledButton, 'Appeler'));
      expect(sos.bottom, lessThanOrEqualTo(568));
      await tester.ensureVisible(find.text('Lire un document'));
      await tester.pump();
      expect(tester.getRect(find.widgetWithText(FilledButton, 'Appeler')), sos);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('le bouton Appeler est visible, rouge et grand dès l\'accueil', (
    tester,
  ) async {
    await _launch(tester);
    expect(find.text('Appeler'), findsOneWidget);
    expect(find.text('Vous appelez Jeanne Martin'), findsOneWidget);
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
    final size = tester.getSize(find.widgetWithText(FilledButton, 'Appeler'));
    expect(size.height, greaterThanOrEqualTo(96));
    expect(size.width, greaterThanOrEqualTo(300));
  });

  testWidgets('autorisation accordée, un appui appelle directement', (
    tester,
  ) async {
    final fake = _FakeCallPlatform(hasPermission: true);
    await _launch(tester, platform: fake);
    await tester.tap(find.text('Appeler'));
    await tester.pumpAndSettle();
    expect(fake.directCalls, ['0612345678']);
    expect(fake.dialerCalls, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('autorisation refusée, un appui ouvre le clavier prérempli', (
    tester,
  ) async {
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
    const message =
        "L'appel n'a pas pu se lancer. Composez le 0612345678 à la main.";
    final fake = _FakeCallPlatform(
      hasPermission: true,
      shouldFailWith: const SosCallException("L'appel a échoué."),
    );
    await _launch(tester, platform: fake);
    await tester.tap(find.text('Appeler'));
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
    expect(find.text('Appeler'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Appeler'),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets(
    'sans numéro partagé, une phrase invite à demander à sa famille',
    (tester) async {
      _tallScreen(tester);
      final fake = _FakeCallPlatform();
      await _launch(tester, contact: null, platform: fake);
      expect(find.text(sosNoSharedNumberMessage), findsOneWidget);
      expect(find.text('Appeler'), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Appeler'),
      );
      expect(button.onPressed, isNull);
      await tester.tap(find.text('Appeler'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(fake.directCalls, isEmpty);
      expect(fake.dialerCalls, isEmpty);
    },
  );

  testWidgets('le message sous le bouton SOS est affiché à 26 px au moins', (
    tester,
  ) async {
    _tallScreen(tester);
    await _launch(tester, contact: null);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text(sosNoSharedNumberMessage),
    );
    final fontSize = paragraph.text.style?.fontSize;
    expect(fontSize, isNotNull);
    expect(fontSize!, greaterThanOrEqualTo(26));
  });

  testWidgets(
    'les textes du journal de l\'aîné sont affichés à 26 px au moins',
    (tester) async {
      await _launch(tester);
      final button = find.text('Les nouvelles');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      final titleParagraph = tester.renderObject<RenderParagraph>(
        find.text('Nouvelle du 6 décembre 2026'),
      );
      expect(titleParagraph.text.style?.fontSize, greaterThanOrEqualTo(26));

      final dateParagraph = tester.renderObject<RenderParagraph>(
        find.text('Publiée le 6 décembre 2026'),
      );
      expect(dateParagraph.text.style?.fontSize, greaterThanOrEqualTo(26));

      final contentParagraph = tester.renderObject<RenderParagraph>(
        find.text('Jeanne a façonné un joli vase ce matin.'),
      );
      expect(contentParagraph.text.style?.fontSize, greaterThanOrEqualTo(26));
    },
  );

  testWidgets('sans fiche liée, la phrase du bouton SOS ne s\'affiche pas', (
    tester,
  ) async {
    await _launch(
      tester,
      linked: _FakeLinkedCareRecipient(const Result.ok(null)),
      contact: null,
    );
    expect(find.text(noLinkedCareRecipientMessage), findsOneWidget);
    expect(find.text(sosNoSharedNumberMessage), findsNothing);
    expect(find.text('Appeler'), findsOneWidget);
  });

  testWidgets(
    'le contact SOS qui ne se charge pas est expliqué et se recharge',
    (tester) async {
      const errorMessage =
          "Le numéro de votre famille n'a pas pu se charger. Réessayez.";
      final fake = _FakeCallPlatform(hasPermission: true);
      final sosLoader = _FakeSosContactLoader(
        const Result.err(AppError(AppErrorCode.unexpected, errorMessage)),
      );
      await _launch(tester, getSosContact: sosLoader.call, platform: fake);

      expect(find.text(errorMessage), findsOneWidget);
      var button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Appeler'),
      );
      expect(button.onPressed, isNull);

      sosLoader.result = const Result.ok(_defaultSosContact);
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();

      button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Appeler'),
      );
      expect(button.onPressed, isNotNull);
      expect(find.text(errorMessage), findsNothing);
      expect(find.text('Vous appelez Jeanne Martin'), findsOneWidget);

      await tester.tap(find.text('Appeler'));
      await tester.pumpAndSettle();
      expect(fake.directCalls, ['0612345678']);
    },
  );

  testWidgets('le bouton est déjà là pendant le chargement du contact', (
    tester,
  ) async {
    final pending = Completer<Result<SosContact?>>();
    final backend = _FakeBackend();
    final controller = AuthController(AuthUseCases.fromRepository(backend));
    await controller.init();
    final fake = _FakeCallPlatform();
    final proposalUseCases = ProposalUseCases.fromRepository(
      _FakeProposalRepository(),
    );
    await tester.pumpWidget(
      App(
        auth: controller,
        getLinkedCareRecipient: () async => const Result.ok(_jeanne),
        getDailyRecap: _FakeGetDailyRecap(Result.ok(_recap())).call,
        speech: _FakeSpeech(),
        loadProposal: proposalUseCases.loadProposal,
        answerProposal: proposalUseCases.answerProposal,
        loadElderJournal: _defaultElderJournalLoader,
        getSosContact: () => pending.future,
        placeSosCall: makePlaceSosCall(platform: fake),
        listMonthlyRecaps: _noRecaps,
        getRecapDownloadUrl: _noDownloadUrl,
      ),
    );
    await tester.pump();
    expect(find.text('Appeler'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Appeler'),
    );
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

      await _launch(tester, getSosContact: sosLoader.call);

      expect(find.text('Vous appelez Jeanne'), findsOneWidget);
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
      expect(find.text('Vous appelez Bernard'), findsOneWidget);
    },
  );

  testWidgets(
    'si la relecture au retour au premier plan échoue, l\'ancien contact reste affiché avec l\'erreur',
    (tester) async {
      _tallScreen(tester);
      const contactA = SosContact(name: 'Jeanne', phone: '06 11 11 11 11');
      const errorMessage =
          "Le numéro de votre famille n'a pas pu se charger. Réessayez.";
      final sosLoader = _FakeSosContactLoader(const Result.ok(contactA));

      await _launch(tester, getSosContact: sosLoader.call);

      expect(find.text('Vous appelez Jeanne'), findsOneWidget);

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
      expect(find.text('Vous appelez Jeanne'), findsOneWidget);
      expect(find.text(errorMessage), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Appeler'),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  testWidgets(
    'libellé long avec grand agrandissement : maxLines 2, ellipse et pas de débordement',
    (tester) async {
      final longName = 'A' * 80;
      final longContact = SosContact(name: longName, phone: '06 12 34 56 78');

      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _launch(tester, contact: longContact);

      expect(tester.takeException(), isNull);
      final textFinder = find.textContaining('Vous appelez');
      expect(textFinder, findsOneWidget);

      final textWidget = tester.widget<Text>(textFinder);
      expect(textWidget.maxLines, 2);
      expect(textWidget.overflow, TextOverflow.ellipsis);
    },
  );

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
