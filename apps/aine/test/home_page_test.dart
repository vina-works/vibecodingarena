import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_aine/app.dart';
import 'package:vca_aine/document_picker.dart';
import 'package:vca_aine/elder_auth_texts.dart';
import 'package:vca_aine/home_page.dart';
import 'package:vca_aine/home_tabs.dart';
import 'package:vca_aine/sos/call_platform.dart';
import 'package:vca_aine/sos/place_sos_call.dart';
import 'package:vca_aine/sos/sos_button.dart';
import 'package:vca_aine/sos/sos_contact.dart';
import 'package:vca_aine/speech.dart';
import 'package:vca_aine/today_date_header.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_messages/vca_messages.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';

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
  String? spoken;

  @override
  Future<Result<void>> speak(String text) async {
    spoken = text;
    return const Result.ok(null);
  }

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

/// Faux fil du cercle : rend [messages] et compte les lectures.
class _FakeThread {
  _FakeThread([this.messages = const []]);

  List<CircleMessage> messages;
  int reads = 0;

  MessagesFeature get feature => MessagesFeature(
    listMessages: ({required careRecipientId}) async {
      reads++;
      return Result.ok(messages);
    },
    sendMessage:
        ({required careRecipientId, required body, caregiversOnly = false}) async =>
        const Result.ok(null),
  );
}

final _kateMessage = CircleMessage(
  id: 'm1',
  careRecipientId: _jeanne.id,
  authorId: 'kate',
  authorName: 'Kate',
  body: 'Papa, tu as aimé le jardin ?',
  createdAt: DateTime.utc(2026, 12, 6, 9),
  isMine: false,
);

Future<Result<List<MonthlyRecap>>> _noRecaps({
  required String careRecipientId,
}) async => const Result.ok([]);

Future<Result<List<UpcomingVisit>>> _noVisits({
  required String careRecipientId,
}) async => const Result.ok([]);

UpcomingVisit _visit(String id, String title, DateTime startsAt) =>
    UpcomingVisit(
      registrationId: id,
      title: title,
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
      location: '',
    );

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

/// Faux serveur Supabase : ne répond qu'à la lecture de l'abonnement, et garde les requêtes
/// reçues pour prouver qu'aucune page de paiement n'est jamais demandée.
class _FakeSubscriptionServer extends http.BaseClient {
  _FakeSubscriptionServer({this.row});

  /// La ligne de `subscriptions` rendue, ou null pour une erreur serveur.
  Map<String, Object?>? row;

  /// Les prochaines réponses, dans l'ordre, avant de revenir à [row] (null : erreur serveur).
  final queue = <Map<String, Object?>?>[];

  /// Quand il est posé, la prochaine réponse attend qu'il se termine (sa ligne est choisie à l'envoi).
  Completer<void>? holdNext;
  final requests = <Uri>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request.url);
    final body = queue.isNotEmpty ? queue.removeAt(0) : row;
    final hold = holdNext;
    holdNext = null;
    if (hold != null) await hold.future;
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body ?? {'message': 'boom'}))),
      body == null ? 500 : 200,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

class _FakeOpener implements UrlOpener {
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return true;
  }
}

Map<String, Object?> _subscriptionRow({String? status, Duration? trialLeft}) =>
    {
      'care_recipient_id': _jeanne.id,
      'status': status,
      'trial_ends_at': DateTime.now()
          .toUtc()
          .add(trialLeft ?? const Duration(days: -3))
          .toIso8601String(),
      'current_period_end': null,
    };

/// Un abonnement actif : l'accueil complet, comme avant le paywall.
final _activeSubscription = _subscriptionRow(status: 'active');

SubscriptionFeature _subscriptionFeature(
  _FakeSubscriptionServer server, [
  _FakeOpener? opener,
]) {
  // Pas de dispose : sous testWidgets, il attend une fermeture réseau qui ne vient jamais. Sans
  // renouvellement automatique du jeton ni temps réel, le client n'ouvre rien à fermer.
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: server,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return SubscriptionFeature(client, opener: opener ?? _FakeOpener());
}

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

/// Ouvre un onglet de l'accueil par son entrée dans la barre du bas.
Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(SimoneBarre), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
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
  _FakeSubscriptionServer? subscriptionServer,
  _FakeOpener? opener,
  ListUpcomingVisits? upcomingVisits,
  ListTodayAgenda? todayAgenda,
  CancelVisit? cancelVisit,
  _FakeSpeech? speech,
  _FakeThread? thread,
}) async {
  final backend = _FakeBackend(displayName: displayName, signedIn: signedIn);
  final controller = AuthController(
    AuthUseCases.fromRepository(backend, texts: elderAuthTexts),
  );
  await controller.init();
  final loader = linked ?? _FakeLinkedCareRecipient(const Result.ok(_jeanne));
  final repo = proposalRepo ?? _FakeProposalRepository();
  final getDailyRecap = recap ?? _FakeGetDailyRecap(Result.ok(_recap()));
  final proposalUseCases = ProposalUseCases.fromRepository(repo);
  final fake = platform ?? _FakeCallPlatform();
  final fakeRecaps = recaps ?? _FakeRecaps();
  final server =
      subscriptionServer ?? _FakeSubscriptionServer(row: _activeSubscription);
  await tester.pumpWidget(
    App(
      auth: controller,
      getLinkedCareRecipient: loader.call,
      getDailyRecap: getDailyRecap.call,
      speech: speech ?? _FakeSpeech(),
      loadProposal: proposalUseCases.loadProposal,
      answerProposal: proposalUseCases.answerProposal,
      listUpcomingVisits: upcomingVisits ?? _noVisits,
      listTodayAgenda: todayAgenda,
      cancelVisit: cancelVisit,
      loadElderJournal: loadElderJournal ?? _defaultElderJournalLoader,
      getSosContact: getSosContact ?? () async => Result.ok(contact),
      placeSosCall: makePlaceSosCall(platform: fake),
      listMonthlyRecaps: fakeRecaps.list,
      getRecapDownloadUrl: fakeRecaps.url,
      openPdf: fakeRecaps.open,
      extractDocumentText: extractDocumentText,
      pickDocument: pickDocument,
      subscription: _subscriptionFeature(server, opener),
      messages: (thread ?? _FakeThread()).feature,
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

/// L'accueil seul, avec la police Roboto du dépôt. Les tests écrivent en
/// Ahem, dont chaque lettre est aussi large que haute : les phrases y passent sur
/// deux fois plus de lignes que sur un téléphone, et un test de hauteur mentirait.
Future<void> _pumpHomeWithRealFont(
  WidgetTester tester, {
  _FakeProposalRepository? proposalRepo,
  _FakeThread? thread,
}) async {
  // Police Roboto (licence Apache 2.0, voir test/fonts/LICENSE.txt) : elle n'est pas
  // présente dans tous les SDK Flutter, par exemple celui de la CI.
  final bytes = File('test/fonts/Roboto-Regular.ttf').readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();

  final backend = _FakeBackend();
  final controller = AuthController(
    AuthUseCases.fromRepository(backend, texts: elderAuthTexts),
  );
  await controller.init();
  final proposals = ProposalUseCases.fromRepository(
    proposalRepo ?? _FakeProposalRepository(),
  );
  final recaps = _FakeRecaps();
  final base = buildSimoneTheme(taille: SimoneTaille.senior);
  await tester.pumpWidget(
    MaterialApp(
      theme: base.copyWith(
        textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
      ),
      home: HomePage(
        controller: controller,
        getLinkedCareRecipient: () async => const Result.ok(_jeanne),
        getDailyRecap: _FakeGetDailyRecap(Result.ok(_recap())).call,
        speech: _FakeSpeech(),
        loadProposal: proposals.loadProposal,
        answerProposal: proposals.answerProposal,
        listUpcomingVisits: _noVisits,
        loadElderJournal: _defaultElderJournalLoader,
        getSosContact: () async => const Result.ok(_defaultSosContact),
        placeSosCall: makePlaceSosCall(platform: _FakeCallPlatform()),
        listMonthlyRecaps: recaps.list,
        getRecapDownloadUrl: recaps.url,
        openPdf: recaps.open,
        subscription: _subscriptionFeature(
          _FakeSubscriptionServer(row: _activeSubscription),
        ),
        messages: (thread ?? _FakeThread()).feature,
      ),
    ),
  );
  await tester.pumpAndSettle();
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

  testWidgets('la connexion vouvoie : mot de passe oublié', (tester) async {
    await _launch(tester, signedIn: false);
    await tester.ensureVisible(find.text('Mot de passe oublié ?'));
    await tester.tap(find.text('Mot de passe oublié ?'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Saisissez votre adresse e-mail. Vous recevrez un lien pour choisir '
        'un nouveau mot de passe.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Saisis ton'), findsNothing);
  });

  testWidgets('la connexion vouvoie : mot de passe vide', (tester) async {
    await _launch(tester, signedIn: false);
    await tester.enterText(find.widgetWithText(TextField, 'E-mail'), 'a@b.fr');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Saisissez votre mot de passe.'), findsOneWidget);
    expect(find.text('Saisis ton mot de passe.'), findsNothing);
  });

  testWidgets("connectée, l'accueil s'ouvre sur la date du jour, comme la maquette", (
    tester,
  ) async {
    final recap = _FakeGetDailyRecap(Result.ok(_recap()));
    await _launch(tester, displayName: 'Mamie', recap: recap);
    expect(find.byType(TodayDateHeader), findsOneWidget);
    // La maquette « Ma journée » n'a pas de salutation : la date en tient lieu.
    expect(find.textContaining('Bonjour'), findsNothing);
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
    expect(find.byType(TodayDateHeader), findsOneWidget);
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
        listUpcomingVisits: _noVisits,
        listMonthlyRecaps: _noRecaps,
        getRecapDownloadUrl: _noDownloadUrl,
        subscription: _subscriptionFeature(
          _FakeSubscriptionServer(row: _activeSubscription),
        ),
        messages: _FakeThread().feature,
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Bonjour'), findsNothing);
    expect(find.text('Se déconnecter'), findsOneWidget);

    pending.complete(const Result.ok(_jeanne));
    await tester.pumpAndSettle();
    expect(find.byType(TodayDateHeader), findsOneWidget);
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
    expect(find.byType(TodayDateHeader), findsNothing);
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
    expect(find.byType(TodayDateHeader), findsOneWidget);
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
      final context = tester.element(find.byType(TodayDateHeader));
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
    final context = tester.element(find.byType(TodayDateHeader));
    expect(Theme.of(context).colorScheme, simoneSombre);
  });

  testWidgets('un réglage système plus grand n\'est pas réduit', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _launch(tester);
    final context = tester.element(find.byType(TodayDateHeader));
    expect(MediaQuery.textScalerOf(context).scale(10), 20);
  });

  testWidgets(
    'une proposition en attente affiche titre, créneau et deux boutons Oui / Non',
    (tester) async {
      final repo = _FakeProposalRepository(
        pendingResult: Result.ok(_sampleProposal),
      );
      await _launch(tester, proposalRepo: repo);
      await _openTab(tester, 'Activités');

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
      await _openTab(tester, 'Activités');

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
      await _openTab(tester, 'Activités');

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
      await _openTab(tester, 'Activités');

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
      expect(find.byType(TodayDateHeader), findsOneWidget);
      await _openTab(tester, 'Activités');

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
      await _openTab(tester, 'Activités');
      expect(find.text('Gym douce'), findsOneWidget);
      await _openTab(tester, 'Journée');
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
        listUpcomingVisits: _noVisits,
        listMonthlyRecaps: _noRecaps,
        getRecapDownloadUrl: _noDownloadUrl,
        subscription: _subscriptionFeature(
          _FakeSubscriptionServer(row: _activeSubscription),
        ),
        messages: _FakeThread().feature,
      ),
    );
    await tester.pump();
    expect(find.text('Les nouvelles'), findsNothing);

    pending.complete(const Result.ok(_jeanne));
    await tester.pumpAndSettle();
    expect(find.text('Les nouvelles'), findsOneWidget);
  });

  testWidgets(
    'les prochaines visites : sous la proposition, avec jour, heure et prénom',
    (tester) async {
      _tallScreen(tester);
      await _launch(
        tester,
        upcomingVisits: ({required careRecipientId}) async => Result.ok([
          // jeudi 10 décembre 2026
          _visit('r1', 'Visite de Bob', DateTime(2026, 12, 10, 15)),
        ]),
      );
      await _openTab(tester, 'Activités');

      expect(find.text('Prochaines visites'), findsOneWidget);
      expect(find.text('Visite de Bob'), findsOneWidget);
      expect(find.text('jeudi 10 décembre à 15 h'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Prochaines visites')).dy,
        greaterThan(tester.getTopLeft(find.byType(ProposalPanel)).dy),
      );
    },
  );

  testWidgets(
    "l'accueil : « Annuler la visite » passe par l'annulation puis relit les visites",
    (tester) async {
      _tallScreen(tester);
      final cancelled = <String>[];
      var reads = 0;
      await _launch(
        tester,
        upcomingVisits: ({required careRecipientId}) async {
          reads++;
          return Result.ok(
            reads == 1
                ? [_visit('r1', 'Visite de Bob', DateTime(2026, 12, 10, 15))]
                : const [],
          );
        },
        cancelVisit: ({required registrationId}) async {
          cancelled.add(registrationId);
          return const Result.ok(null);
        },
      );
      await _openTab(tester, 'Activités');

      await tester.ensureVisible(find.text('Annuler la visite'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annuler la visite'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oui, annuler'));
      await tester.pumpAndSettle();

      expect(cancelled, ['r1']);
      expect(find.text('Visite de Bob'), findsNothing);
    },
  );

  testWidgets(
    'après un Oui, la carte relit les visites et montre la visite acceptée',
    (tester) async {
      _tallScreen(tester);
      final repo = _FakeProposalRepository(
        pendingResult: Result.ok(_sampleProposal),
      );
      var reads = 0;
      await _launch(
        tester,
        proposalRepo: repo,
        upcomingVisits: ({required careRecipientId}) async {
          reads++;
          return Result.ok([
            // La visite n'existe dans l'agenda qu'une fois la proposition acceptée.
            if (repo.answerCalls > 0)
              _visit('r1', 'Visite de Bob', DateTime(2026, 12, 10, 15)),
          ]);
        },
      );
      await _openTab(tester, 'Activités');
      expect(find.text('Prochaines visites'), findsNothing);
      expect(reads, 1);

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Oui'));
      await tester.tap(find.widgetWithText(FilledButton, 'Oui'));
      await tester.pumpAndSettle();

      expect(reads, 2);
      expect(find.text('Prochaines visites'), findsOneWidget);
      expect(find.text('Visite de Bob'), findsOneWidget);
    },
  );

  testWidgets(
    'un Non ne relit pas les visites',
    (tester) async {
      _tallScreen(tester);
      final repo = _FakeProposalRepository(
        pendingResult: Result.ok(_sampleProposal),
      );
      var reads = 0;
      await _launch(
        tester,
        proposalRepo: repo,
        upcomingVisits: ({required careRecipientId}) async {
          reads++;
          return const Result.ok([]);
        },
      );
      await _openTab(tester, 'Activités');

      await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Non'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Non'));
      await tester.pumpAndSettle();

      expect(repo.answerCalls, 1);
      expect(reads, 1);
    },
  );

  testWidgets(
    'des visites qui ne se chargent pas ne cachent ni le SOS ni le reste',
    (tester) async {
      _tallScreen(tester);
      await _launch(
        tester,
        upcomingVisits: ({required careRecipientId}) async => const Result.err(
          AppError(
            AppErrorCode.unexpected,
            "Vos visites n'ont pas pu se charger. Réessayez.",
          ),
        ),
      );

      await _openTab(tester, 'Activités');
      expect(
        find.text("Vos visites n'ont pas pu se charger. Réessayez."),
        findsOneWidget,
      );
      await _openTab(tester, 'Appeler');
      expect(find.widgetWithText(FilledButton, 'Appeler'), findsOneWidget);
      await _openTab(tester, 'Journée');
      expect(find.text('Les nouvelles'), findsOneWidget);
    },
  );

  testWidgets(
    "avec trois visites sur 320 x 568, l'entrée Appeler reste en bas et visible",
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _launch(
        tester,
        upcomingVisits: ({required careRecipientId}) async => Result.ok([
          _visit('r1', 'Visite de Ada', DateTime(2026, 12, 7, 10)),
          _visit('r2', 'Visite de Bob', DateTime(2026, 12, 8, 10)),
          _visit('r3', 'Visite de Cléo', DateTime(2026, 12, 9, 10)),
        ]),
      );

      await _openTab(tester, 'Activités');

      final call = find.descendant(
        of: find.byType(SimoneBarre),
        matching: find.text('Appeler'),
      );
      final entry = tester.getRect(call);
      expect(entry.bottom, lessThanOrEqualTo(568));
      await tester.ensureVisible(find.text('Visite de Cléo'));
      await tester.pump();
      expect(tester.getRect(call), entry);
    },
  );

  testWidgets(
    "sur un petit écran, l'entrée Appeler reste en bas et visible, le reste défile",
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _launch(tester);

      final call = find.descendant(
        of: find.byType(SimoneBarre),
        matching: find.text('Appeler'),
      );
      final entry = tester.getRect(call);
      expect(entry.top, greaterThanOrEqualTo(0));
      expect(entry.bottom, lessThanOrEqualTo(568));
      // La journée est dans la zone qui défile : elle se rejoint en faisant défiler.
      expect(find.byType(SingleChildScrollView), findsWidgets);
      await tester.ensureVisible(find.text('Se déconnecter'));
      await tester.pump();
      expect(tester.getRect(call), entry);
    },
  );

  testWidgets("l'accueil : le récap vocal lit aussi la visite du jour", (
    tester,
  ) async {
    _tallScreen(tester);
    final speech = _FakeSpeech();
    await _launch(
      tester,
      speech: speech,
      recap: _FakeGetDailyRecap(
        Result.ok(
          DailyRecap(
            careRecipientId: _jeanne.id,
            day: DateTime.now(),
            entries: const [],
          ),
        ),
      ),
      todayAgenda: ({required String careRecipientId}) async => Result.ok([
        AgendaEntry(
          registrationId: 'inscription-1',
          title: 'Visite de Marie',
          startsAt: DateTime(2026, 12, 6, 15, 30),
          endsAt: DateTime(2026, 12, 6, 16, 30),
          location: null,
          isVisit: true,
        ),
      ]),
    );

    await tester.ensureVisible(find.text('Écouter'));
    await tester.pump();
    await tester.tap(find.text('Écouter'));
    await tester.pumpAndSettle();

    expect(
      speech.spoken,
      'Voici votre journée. Visite de Marie, à 15 heures 30.',
    );
  });

  testWidgets("l'accueil montre les moments du jour sous « Aujourd'hui »", (tester) async {
    _tallScreen(tester);
    String? askedFor;
    await _launch(
      tester,
      todayAgenda: ({required String careRecipientId}) async {
        askedFor = careRecipientId;
        return Result.ok([
          AgendaEntry(
            registrationId: 'inscription-1',
            title: 'Visite de Marie',
            startsAt: DateTime(2026, 12, 6, 15),
            endsAt: DateTime(2026, 12, 6, 16),
            location: null,
            isVisit: true,
          ),
        ]);
      },
    );

    expect(askedFor, _jeanne.id);
    expect(find.text("Aujourd'hui"), findsOneWidget);
    expect(find.text('15 h'), findsOneWidget);
    expect(find.text('Visite de Marie'), findsOneWidget);
    // La journée se lit avant le bouton Écouter, comme sur la maquette.
    expect(
      tester.getTopLeft(find.text('Visite de Marie')).dy,
      lessThan(tester.getTopLeft(find.text('Écouter')).dy),
    );
  });

  testWidgets("une visite annulée sur l'accueil quitte aussi « Aujourd'hui »", (tester) async {
    _tallScreen(tester);
    var agendaReads = 0;
    var cancelledOnce = false;
    final today = DateTime.now();
    final visit = DateTime(today.year, today.month, today.day, 23, 30);
    await _launch(
      tester,
      todayAgenda: ({required String careRecipientId}) async {
        agendaReads++;
        return Result.ok([
          if (!cancelledOnce)
            AgendaEntry(
              registrationId: 'r1',
              title: 'Visite de Bob',
              startsAt: visit,
              endsAt: visit.add(const Duration(minutes: 20)),
              location: null,
              isVisit: true,
            ),
        ]);
      },
      upcomingVisits: ({required careRecipientId}) async =>
          Result.ok(cancelledOnce ? const [] : [_visit('r1', 'Visite de Bob', visit)]),
      cancelVisit: ({required registrationId}) async {
        cancelledOnce = true;
        return const Result.ok(null);
      },
    );
    expect(find.text('23 h 30'), findsOneWidget);
    final readsBefore = agendaReads;

    await _openTab(tester, 'Activités');
    await tester.ensureVisible(find.text('Annuler la visite'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler la visite'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oui, annuler'));
    await tester.pumpAndSettle();
    await _openTab(tester, 'Journée');

    expect(agendaReads, greaterThan(readsBefore));
    expect(find.text('23 h 30'), findsNothing);
    expect(find.text("Aujourd'hui"), findsNothing);
  });

  testWidgets("sans agenda branché, l'accueil n'affiche pas « Aujourd'hui »", (tester) async {
    await _launch(tester);

    expect(find.text("Aujourd'hui"), findsNothing);
  });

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

  testWidgets(
    "sans carnet encore, l'accueil n'affiche aucun message de Carnet",
    (tester) async {
      await _launch(tester);

      expect(find.textContaining('carnet'), findsNothing);
      expect(find.text('Votre carnet du mois'), findsNothing);
    },
  );

  // Décision d'Antoine du 6 décembre : l'app Aîné passe en quatre onglets, comme les maquettes
  // robert-journee, robert-activite, robert-messages et robert-appeler.
  group('quatre onglets, comme les maquettes', () {
    Finder entry(String label) => find.descendant(
      of: find.byType(SimoneBarre),
      matching: find.text(label),
    );

    testWidgets('la barre du bas : Journée, Activités, Messages, Appeler', (
      tester,
    ) async {
      await _launch(tester);

      final labels = ['Journée', 'Activités', 'Messages', 'Appeler'];
      final lefts = [for (final l in labels) tester.getRect(entry(l)).left];
      expect(lefts, [...lefts]..sort());
      expect(
        tester.widget<SimoneBarre>(find.byType(SimoneBarre)).selectedIndex,
        0,
      );
      expect(
        tester.getSize(find.byType(SimoneBarre)).height,
        SimoneTaille.senior.barre,
      );
    });

    testWidgets(
      'les libellés du menu sont en 20 px gras, pour tenir à quatre',
      (tester) async {
        await _launch(tester);

        for (final label in ['Journée', 'Activités', 'Messages', 'Appeler']) {
          final style = tester.widget<Text>(entry(label)).style!;
          expect(style.fontSize, 20, reason: label);
          expect(
            style.fontWeight!.value,
            greaterThanOrEqualTo(700),
            reason: label,
          );
        }
      },
    );

    testWidgets('Journée ne montre ni la proposition ni le bouton SOS', (
      tester,
    ) async {
      await _launch(
        tester,
        proposalRepo: _FakeProposalRepository(
          pendingResult: Result.ok(_sampleProposal),
        ),
      );

      expect(find.byType(TodayDateHeader), findsOneWidget);
      expect(find.text('Gym douce'), findsNothing);
      expect(find.byType(SosButton), findsNothing);
    });

    testWidgets('Activités montre la proposition et les prochaines visites', (
      tester,
    ) async {
      _tallScreen(tester);
      await _launch(
        tester,
        proposalRepo: _FakeProposalRepository(
          pendingResult: Result.ok(_sampleProposal),
        ),
        upcomingVisits: ({required careRecipientId}) async => Result.ok([
          _visit('r1', 'Visite de Bob', DateTime(2026, 12, 10, 15)),
        ]),
      );
      await _openTab(tester, 'Activités');

      expect(
        tester.widget<SimoneBarre>(find.byType(SimoneBarre)).selectedIndex,
        1,
      );
      expect(find.text('Gym douce'), findsOneWidget);
      expect(find.text('Visite de Bob'), findsOneWidget);
      expect(find.byType(TodayDateHeader), findsNothing);
    });

    testWidgets("un onglet commence en haut de l'écran, comme les maquettes", (
      tester,
    ) async {
      await _launch(tester);

      expect(tester.getTopLeft(find.byType(TodayDateHeader)).dy, 24);
      await _openTab(tester, 'Appeler');
      expect(tester.getTopLeft(find.byType(SosButton)).dy, 24);
    });

    testWidgets(
      'Messages : une phrase au vouvoiement tant que rien n\'arrive',
      (tester) async {
        await _launch(tester);
        await _openTab(tester, 'Messages');

        expect(
          noCircleMessagesMessage,
          'Pas encore de message de vos proches.',
        );
        expect(find.text(noCircleMessagesMessage), findsOneWidget);
      },
    );

    testWidgets('Appeler montre le bouton SOS et le nom appelé', (
      tester,
    ) async {
      await _launch(tester);
      await _openTab(tester, 'Appeler');

      expect(find.byType(SosButton), findsOneWidget);
      expect(find.text('Vous appelez Jeanne Martin'), findsOneWidget);
    });

    testWidgets('texte deux fois plus grand : la barre ne déborde pas', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _launch(tester);

      expect(entry('Activités'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // #310 voulait tout l'accueil sur un seul écran. Antoine a tranché le 6 décembre : l'app Aîné
  // passe en quatre onglets, comme les maquettes. L'exigence devient : chaque onglet tient sur
  // 375 x 667 sans défiler, et la barre du bas reste visible.
  group('un jour sans rien de prévu, sur 375 x 667 (#310)', () {
    void smallPhone(WidgetTester tester) {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    final tabs = <String, List<Finder>>{
      'Journée': [
        find.text('Écouter'),
        find.text('Les nouvelles'),
        find.text('Se déconnecter'),
      ],
      'Activités': [find.text('Aucune activité proposée pour le moment.')],
      'Messages': [find.text(noCircleMessagesMessage)],
      'Appeler': [
        find.widgetWithText(FilledButton, sosButtonLabel),
        find.text('Vous appelez Jeanne Martin'),
      ],
    };
    for (final MapEntry(key: tab, value: shown) in tabs.entries) {
      testWidgets(
        "l'onglet $tab ne défile pas et tient au-dessus de la barre",
        (tester) async {
          smallPhone(tester);
          await _pumpHomeWithRealFont(tester);
          await _openTab(tester, tab);

          final bar = tester.getRect(find.byType(SimoneBarre));
          expect(bar.top, greaterThan(0));
          expect(bar.bottom, lessThanOrEqualTo(667));
          final scrollables = tester.stateList<ScrollableState>(
            find.descendant(
              of: find.byType(HomePage),
              matching: find.byType(Scrollable),
            ),
          );
          expect(scrollables, isNotEmpty);
          for (final scrollable in scrollables) {
            expect(scrollable.position.maxScrollExtent, 0);
          }
          final screen = Rect.fromLTRB(0, 0, 375, bar.top);
          for (final finder in shown) {
            final rect = tester.getRect(finder);
            expect(screen.contains(rect.topLeft), isTrue, reason: '$finder');
            expect(
              screen.contains(rect.bottomRight),
              isTrue,
              reason: '$finder',
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('Messages : le dernier message tient, relu à chaque ouverture', (
      tester,
    ) async {
      smallPhone(tester);
      final thread = _FakeThread([_kateMessage]);
      await _pumpHomeWithRealFont(tester, thread: thread);
      await _openTab(tester, 'Messages');

      expect(find.text('Kate vous a écrit'), findsOneWidget);
      final bar = tester.getRect(find.byType(SimoneBarre));
      final reply = find.widgetWithText(FilledButton, 'Répondre');
      expect(tester.getRect(reply).bottom, lessThanOrEqualTo(bar.top));
      final reads = thread.reads;
      await _openTab(tester, 'Journée');
      await _openTab(tester, 'Messages');
      expect(thread.reads, reads + 1);
    });

    testWidgets("« Écouter » a la hauteur d'un bouton senior (84 px)", (
      tester,
    ) async {
      smallPhone(tester);
      await _launch(tester);

      final button = find.ancestor(
        of: find.text('Écouter'),
        matching: find.byType(FilledButton),
      );
      expect(tester.getSize(button).height, SimoneTaille.senior.cible);
    });

    testWidgets('sans proposition, le cadre ne réserve pas 340 px', (
      tester,
    ) async {
      smallPhone(tester);
      await _launch(tester);
      await _openTab(tester, 'Activités');

      expect(
        find.text('Aucune activité proposée pour le moment.'),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(ProposalPanel)).height, lessThan(200));
    });

    testWidgets(
      'avec une proposition, le cadre garde 340 px et la barre reste visible',
      (tester) async {
        smallPhone(tester);
        await _launch(
          tester,
          proposalRepo: _FakeProposalRepository(
            pendingResult: Result.ok(_sampleProposal),
          ),
        );
        await _openTab(tester, 'Activités');

        expect(tester.getSize(find.byType(ProposalPanel)).height, 340);
        final bar = tester.getRect(find.byType(SimoneBarre));
        expect(bar.bottom, lessThanOrEqualTo(667));
        final oui = find.widgetWithText(FilledButton, 'Oui');
        expect(tester.getRect(oui).bottom, lessThanOrEqualTo(bar.top));
        expect(
          tester.getSize(oui).height,
          greaterThanOrEqualTo(SimoneTaille.senior.cible),
        );
      },
    );

    testWidgets("texte agrandi : l'onglet défile, une barre le montre", (
      tester,
    ) async {
      smallPhone(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _launch(tester);

      final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
      expect(bar.thumbVisibility, isTrue);
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(Scrollbar),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.maxScrollExtent, greaterThan(0));
      expect(tester.getRect(find.byType(SimoneBarre)).bottom, 667);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    "petit écran avec un carnet : l'entrée Appeler reste en bas et visible, le carnet se rejoint",
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _launch(
        tester,
        recaps: _FakeRecaps(items: [_monthlyRecap('2026-11')]),
      );

      final call = find.descendant(
        of: find.byType(SimoneBarre),
        matching: find.text('Appeler'),
      );
      final bar = tester.getRect(find.byType(SimoneBarre));
      final entry = tester.getRect(call);
      expect(bar.bottom, lessThanOrEqualTo(568));
      final open = find.widgetWithText(FilledButton, 'Ouvrir mon carnet');
      await tester.ensureVisible(open);
      await tester.pump();
      expect(tester.getRect(open).bottom, lessThanOrEqualTo(bar.top));
      expect(tester.getRect(call), entry);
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
    "petit écran avec lecture de document : l'entrée Appeler reste en bas et visible",
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _launch(
        tester,
        extractDocumentText: (_) async => const Result.ok(OcrResult(text: 'x')),
        pickDocument: (_) async => null,
      );

      final call = find.descendant(
        of: find.byType(SimoneBarre),
        matching: find.text('Appeler'),
      );
      final entry = tester.getRect(call);
      expect(entry.bottom, lessThanOrEqualTo(568));
      await tester.ensureVisible(find.text('Lire un document'));
      await tester.pump();
      expect(tester.getRect(call), entry);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('le bouton Appeler est visible, rouge et grand dans l\'onglet Appeler', (
    tester,
  ) async {
    await _launch(tester);
    await _openTab(tester, 'Appeler');
    expect(find.byType(SosButton), findsOneWidget);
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
    await _openTab(tester, 'Appeler');
    await tester.tap(find.byType(SosButton));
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
    await _openTab(tester, 'Appeler');
    await tester.tap(find.byType(SosButton));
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
    await _openTab(tester, 'Appeler');
    await tester.tap(find.byType(SosButton));
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
    expect(find.byType(SosButton), findsOneWidget);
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
      await _openTab(tester, 'Appeler');
      expect(find.text(sosNoSharedNumberMessage), findsOneWidget);
      expect(find.byType(SosButton), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Appeler'),
      );
      expect(button.onPressed, isNull);
      await tester.tap(find.byType(SosButton), warnIfMissed: false);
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
    await _openTab(tester, 'Appeler');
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
    expect(find.byType(SosButton), findsOneWidget);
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
      await _openTab(tester, 'Appeler');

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

      await tester.tap(find.byType(SosButton));
      await tester.pumpAndSettle();
      expect(fake.directCalls, ['0612345678']);
    },
  );

  testWidgets("le numéro appelé est écrit dans le bouton Appeler", (
    tester,
  ) async {
    await _launch(
      tester,
      contact: const SosContact(name: 'Paula Martin', phone: '0612345678'),
    );
    await _openTab(tester, 'Appeler');

    expect(find.text('Vous appelez Paula Martin'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(FilledButton, sosButtonLabel),
        matching: find.text('06 12 34 56 78'),
      ),
      findsOneWidget,
    );
  });

  testWidgets("sans numéro partagé, aucun numéro n'est écrit", (tester) async {
    await _launch(tester, getSosContact: () async => const Result.ok(null));
    await _openTab(tester, 'Appeler');

    expect(find.textContaining('Vous appelez'), findsNothing);
    // Le bouton ne porte que « Appeler » : aucun numéro, quel que soit son format.
    expect(
      find.descendant(
        of: find.widgetWithText(FilledButton, sosButtonLabel),
        matching: find.byType(Text),
      ),
      findsOneWidget,
    );
  });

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
        listUpcomingVisits: _noVisits,
        listMonthlyRecaps: _noRecaps,
        getRecapDownloadUrl: _noDownloadUrl,
        subscription: _subscriptionFeature(
          _FakeSubscriptionServer(row: _activeSubscription),
        ),
        messages: _FakeThread().feature,
      ),
    );
    await tester.pump();
    await _openTab(tester, 'Appeler');
    expect(find.byType(SosButton), findsOneWidget);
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
      await _openTab(tester, 'Appeler');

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
      await _openTab(tester, 'Appeler');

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
      await _openTab(tester, 'Appeler');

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
    await _openTab(tester, 'Appeler');
    fake.gate = gate;
    await tester.tap(find.byType(SosButton));
    await tester.pump();
    await tester.tap(find.byType(SosButton), warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(fake.directCalls, ['0612345678']);
  });

  group('abonnement : sans accès actif, le paywall remplace l\'accueil', () {
    const eldersText =
        "Vous n'avez rien à faire pour l'instant. La personne de votre famille "
        "qui s'occupe de vous doit s'abonner.";

    void expectNoPurchase(
      WidgetTester tester,
      _FakeSubscriptionServer server,
      _FakeOpener opener,
    ) {
      expect(find.text("S'abonner"), findsNothing);
      expect(find.text("Gérer l'abonnement"), findsNothing);
      expect(find.textContaining('€'), findsNothing);
      expect(find.textContaining('Stripe'), findsNothing);
      // Aucune page de paiement n'est demandée ni ouverte : seule la lecture passe.
      expect(opener.opened, isEmpty);
      expect(server.requests.map((u) => u.path).toSet(), {
        '/rest/v1/subscriptions',
      });
    }

    testWidgets(
      "essai fini : message au « vous », sans prix ni achat, SOS et déconnexion gardés",
      (tester) async {
        _tallScreen(tester);
        final server = _FakeSubscriptionServer(row: _subscriptionRow());
        final opener = _FakeOpener();
        final platform = _FakeCallPlatform(hasPermission: true);
        await _launch(
          tester,
          subscriptionServer: server,
          opener: opener,
          platform: platform,
        );

        expect(find.text(eldersText), findsOneWidget);
        expectNoPurchase(tester, server, opener);
        // L'accueil est remplacé : ni salutation, ni proposition, ni récap.
        expect(find.byType(TodayDateHeader), findsNothing);
        expect(find.text('Les nouvelles'), findsNothing);
        expect(find.text('Écouter'), findsNothing);
        // La sécurité d'abord : le SOS appelle, et la déconnexion reste là.
        expect(find.text('Se déconnecter'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Appeler'));
        await tester.pumpAndSettle();
        expect(platform.directCalls, ['0612345678']);
      },
    );

    testWidgets("abonnement impayé : le message dit de régler l'abonnement", (
      tester,
    ) async {
      final server = _FakeSubscriptionServer(
        row: _subscriptionRow(status: 'past_due'),
      );
      final opener = _FakeOpener();
      await _launch(tester, subscriptionServer: server, opener: opener);

      expect(find.textContaining("doit régler l'abonnement"), findsOneWidget);
      expectNoPurchase(tester, server, opener);
    });

    testWidgets('le message ne tutoie pas', (tester) async {
      await _launch(
        tester,
        subscriptionServer: _FakeSubscriptionServer(row: _subscriptionRow()),
      );

      // Le paywall seul : la phrase « Tu appelles » du SOS est antérieure à ce ticket.
      final paywall = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'PaywallPage',
      );
      expect(paywall, findsOneWidget);
      expect(
        find.descendant(of: paywall, matching: find.byType(Text)),
        findsWidgets,
      );
      final tutoiement = RegExp(
        r'\b(te|ton|ta|toi|tu)\b',
        caseSensitive: false,
      );
      expect(
        find.descendant(of: paywall, matching: find.textContaining(tutoiement)),
        findsNothing,
      );
    });

    testWidgets(
      'les boutons gardent la taille du gabarit senior, le texte du paywall aussi',
      (tester) async {
        _tallScreen(tester);
        await _launch(
          tester,
          subscriptionServer: _FakeSubscriptionServer(row: _subscriptionRow()),
        );

        final sos = tester.getSize(
          find.widgetWithText(FilledButton, 'Appeler'),
        );
        expect(sos.height, greaterThanOrEqualTo(84));
        final signOut = tester.getSize(
          find.widgetWithText(OutlinedButton, 'Se déconnecter'),
        );
        expect(signOut.height, greaterThanOrEqualTo(84));
        final check = tester.getSize(
          find.widgetWithText(FilledButton, 'Vérifier à nouveau'),
        );
        expect(check.height, greaterThanOrEqualTo(84));
        final text = tester.widget<Text>(find.text(eldersText));
        final context = tester.element(find.text(eldersText));
        final size =
            (text.style?.fontSize ??
            DefaultTextStyle.of(context).style.fontSize);
        expect(size, greaterThanOrEqualTo(26));
      },
    );

    testWidgets(
      'petit écran et texte agrandi : rien ne déborde, le SOS reste visible',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _launch(
          tester,
          subscriptionServer: _FakeSubscriptionServer(row: _subscriptionRow()),
        );

        expect(tester.takeException(), isNull);
        expect(find.text(eldersText), findsOneWidget);
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Appeler'),
        );
        await tester.pump();
        expect(
          tester.getRect(find.widgetWithText(FilledButton, 'Appeler')).bottom,
          lessThanOrEqualTo(568),
        );
      },
    );

    testWidgets("au retour au premier plan, l'accès payé rouvre l'accueil", (
      tester,
    ) async {
      final server = _FakeSubscriptionServer(row: _subscriptionRow());
      await _launch(tester, subscriptionServer: server);
      expect(find.text(eldersText), findsOneWidget);

      server.row = _activeSubscription;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text(eldersText), findsNothing);
      expect(find.byType(TodayDateHeader), findsOneWidget);
    });

    testWidgets(
      "« Vérifier à nouveau » relit l'abonnement sans quitter l'app",
      (tester) async {
        _tallScreen(tester);
        final server = _FakeSubscriptionServer(row: _subscriptionRow());
        await _launch(tester, subscriptionServer: server);

        server.row = _activeSubscription;
        await tester.tap(find.text('Vérifier à nouveau'));
        await tester.pumpAndSettle();

        expect(find.byType(TodayDateHeader), findsOneWidget);
        expect(find.text('Vérifier à nouveau'), findsNothing);
      },
    );

    testWidgets(
      "« Vérifier à nouveau » qui échoue le dit, sans rouvrir l'accueil",
      (tester) async {
        _tallScreen(tester);
        final server = _FakeSubscriptionServer(row: _subscriptionRow());
        await _launch(tester, subscriptionServer: server);

        server.row = null;
        var reads = server.requests.length;
        // Le texte de l'app Aîné fait 26 px : la phrase d'erreur peut pousser
        // le bouton hors du cadre, on s'assure qu'il est visible avant d'appuyer.
        await tester.ensureVisible(find.text('Vérifier à nouveau'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vérifier à nouveau'));
        await tester.pumpAndSettle();
        // Une seule lecture : le paywall n'est pas recréé, il ne relit pas.
        expect(server.requests.length - reads, 1);

        expect(
          find.text(
            "Nous n'avons pas pu vérifier votre accès. Réessayez dans un instant.",
          ),
          findsOneWidget,
        );
        expect(find.text(eldersText), findsOneWidget);
        expect(find.byType(TodayDateHeader), findsNothing);

        // La lecture suivante réussit : la phrase d'erreur disparaît.
        server.row = _subscriptionRow();
        reads = server.requests.length;
        await tester.ensureVisible(find.text('Vérifier à nouveau'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vérifier à nouveau'));
        await tester.pumpAndSettle();
        expect(find.textContaining("pas pu vérifier"), findsNothing);
        // Deux lectures : celle de l'accueil, puis celle du paywall recréé.
        expect(server.requests.length - reads, 2);
      },
    );

    testWidgets(
      "« Réessayer » de l'écran d'abonnement rouvre l'accueil quand l'accès est devenu actif (#317)",
      (tester) async {
        _tallScreen(tester);
        // L'accueil lit « arrêté », puis la lecture de l'écran d'abonnement échoue.
        final server = _FakeSubscriptionServer(row: _activeSubscription)
          ..queue.addAll([_subscriptionRow(), null]);
        await _launch(tester, subscriptionServer: server);
        expect(
          find.text(
            "L'abonnement n'a pas pu être lu. Réessayez dans un instant.",
          ),
          findsOneWidget,
        );

        // Le paiement est arrivé : « Réessayer » le lit, et l'accueil revient sans « Vérifier à nouveau ».
        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();

        expect(find.byType(TodayDateHeader), findsOneWidget);
        expect(find.text(eldersText), findsNothing);
      },
    );

    testWidgets(
      "l'écran d'abonnement qui lit un accès actif avant l'accueil le rouvre (#317)",
      (tester) async {
        _tallScreen(tester);
        // L'accueil lit « arrêté », le webhook écrit, l'écran d'abonnement lit « actif ».
        final server = _FakeSubscriptionServer(row: _activeSubscription)
          ..queue.add(_subscriptionRow());
        await _launch(tester, subscriptionServer: server);

        expect(find.byType(TodayDateHeader), findsOneWidget);
        expect(find.text(eldersText), findsNothing);
      },
    );

    testWidgets(
      "une lecture de l'accueil plus ancienne ne referme pas l'accueil rouvert (#317)",
      (tester) async {
        _tallScreen(tester);
        final server = _FakeSubscriptionServer(row: _subscriptionRow());
        await _launch(tester, subscriptionServer: server);
        expect(find.text(eldersText), findsOneWidget);

        // Retour dans l'app : la lecture de l'accueil part la première, « arrêté », et reste en vol.
        // Celle de l'écran d'abonnement lit « actif » et rouvre l'accueil.
        final late = Completer<void>();
        server.holdNext = late;
        server.queue.addAll([_subscriptionRow(), _activeSubscription]);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.byType(TodayDateHeader), findsOneWidget);

        late.complete();
        await tester.pumpAndSettle();
        expect(find.byType(TodayDateHeader), findsOneWidget);
        expect(find.text(eldersText), findsNothing);
      },
    );

    testWidgets(
      "une lecture de l'écran d'abonnement qui échoue ne rouvre pas l'accueil (#317)",
      (tester) async {
        _tallScreen(tester);
        final server = _FakeSubscriptionServer(row: null)
          ..queue.add(_subscriptionRow());
        await _launch(tester, subscriptionServer: server);

        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            "L'abonnement n'a pas pu être lu. Réessayez dans un instant.",
          ),
          findsOneWidget,
        );
        expect(find.byType(TodayDateHeader), findsNothing);
      },
    );

    testWidgets(
      "si l'accès s'arrête pendant que l'app est ouverte, le retour au premier plan affiche le paywall",
      (tester) async {
        final server = _FakeSubscriptionServer(row: _activeSubscription);
        await _launch(tester, subscriptionServer: server);
        expect(find.byType(TodayDateHeader), findsOneWidget);

        server.row = _subscriptionRow(status: 'canceled');
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(find.text(eldersText), findsOneWidget);
        expect(find.byType(TodayDateHeader), findsNothing);
      },
    );
  });

  group("abonnement : avec accès, l'accueil est inchangé", () {
    testWidgets("sans fiche liée, l'abonnement n'est pas lu", (tester) async {
      final server = _FakeSubscriptionServer(row: _subscriptionRow());
      await _launch(
        tester,
        subscriptionServer: server,
        linked: _FakeLinkedCareRecipient(const Result.ok(null)),
      );

      expect(find.text(noLinkedCareRecipientMessage), findsOneWidget);
      expect(find.textContaining("doit s'abonner"), findsNothing);
      expect(server.requests, isEmpty);
    });

    testWidgets('abonnement actif : pas de paywall', (tester) async {
      await _launch(
        tester,
        subscriptionServer: _FakeSubscriptionServer(row: _activeSubscription),
      );

      expect(find.byType(TodayDateHeader), findsOneWidget);
      expect(find.textContaining("doit s'abonner"), findsNothing);
      expect(find.text('Vérifier à nouveau'), findsNothing);
    });

    testWidgets("essai en cours : pas de paywall, l'accueil complet", (
      tester,
    ) async {
      await _launch(
        tester,
        subscriptionServer: _FakeSubscriptionServer(
          row: _subscriptionRow(trialLeft: const Duration(days: 5)),
        ),
      );

      expect(find.byType(TodayDateHeader), findsOneWidget);
      expect(find.textContaining("doit s'abonner"), findsNothing);
    });

    // Décision d'Antoine (6 décembre) : la bannière d'essai ne s'affiche qu'à
    // la famille. L'aîné ne paie pas : rien ne lui parle d'essai ni de jours.
    final trialWords = RegExp(
      r"essai|\bjours?\b|Il vous reste",
      caseSensitive: false,
    );

    testWidgets("essai en cours : ni bandeau d'essai ni jours restants", (
      tester,
    ) async {
      await _launch(
        tester,
        subscriptionServer: _FakeSubscriptionServer(
          row: _subscriptionRow(trialLeft: const Duration(days: 5)),
        ),
      );

      expect(find.byType(TodayDateHeader), findsOneWidget);
      // Les quatre onglets restent montés : skipOffstage faux les regarde tous.
      expect(find.byType(TrialBanner, skipOffstage: false), findsNothing);
      expect(
        find.textContaining(trialWords, skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets(
      "l'écran d'abonnement qui lit un essai en cours ne montre jamais le bandeau",
      (tester) async {
        // L'accueil lit « arrêté », puis l'écran d'abonnement relit et trouve
        // l'essai qui court : aucune image ne doit montrer le décompte.
        final server = _FakeSubscriptionServer(
          row: _subscriptionRow(trialLeft: const Duration(days: 5)),
        )..queue.add(_subscriptionRow());
        var watching = true;
        final seen = <String>[];
        addTearDown(() => watching = false);
        // Chaque image dessinée est regardée, pas seulement la dernière.
        tester.binding.addPersistentFrameCallback((_) {
          if (!watching) return;
          final texts = find.textContaining(trialWords, skipOffstage: false);
          for (final e in texts.evaluate()) {
            seen.add((e.widget as Text).data ?? '');
          }
          final banners = find.byType(TrialBanner, skipOffstage: false);
          if (banners.evaluate().isNotEmpty) seen.add('TrialBanner');
        });

        await _launch(tester, subscriptionServer: server);

        expect(seen, isEmpty);
        // L'accès est ouvert : l'accueil revient, le SOS avec lui.
        expect(find.byType(TodayDateHeader), findsOneWidget);
      },
    );

    testWidgets(
      "l'abonnement illisible ne coupe pas l'accueil : la base garde la barrière",
      (tester) async {
        await _launch(tester, subscriptionServer: _FakeSubscriptionServer());

        expect(find.byType(TodayDateHeader), findsOneWidget);
        expect(find.textContaining("doit s'abonner"), findsNothing);
      },
    );
  });
}
