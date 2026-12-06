import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_organizations/vca_organizations.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_web/app.dart';
import 'package:vca_web/app_logo.dart';

class _FakeAuthRepo implements AuthRepository {
  Profile? signedInProfile;

  @override
  Future<Result<Profile?>> currentProfile() async => Result.ok(signedInProfile);

  @override
  Stream<void> get passwordRecoveryStarted => const Stream.empty();

  @override
  Future<Result<void>> requestPasswordReset(String email) async =>
      const Result.ok(null);

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) async {
    signedInProfile = Profile(
      id: 'u1',
      email: email,
      displayName: 'Sarah',
      role: AppRole.user,
    );
    return Result.ok(signedInProfile!);
  }

  @override
  Future<Result<void>> signOut() async {
    signedInProfile = null;
    return const Result.ok(null);
  }

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async => const Result.ok(null);

  @override
  Future<Result<void>> updatePassword(String newPassword) async =>
      const Result.ok(null);
}

class _FakeOrgRepo implements OrganizationRepository {
  Organization? current;

  @override
  Future<Result<Organization?>> getMyOrganization() async => Result.ok(current);

  @override
  Future<Result<Organization>> saveMyOrganization({
    required String name,
    required OrganizationType type,
    required String address,
  }) async {
    current = Organization(
      id: 'org-1',
      name: name,
      type: type,
      address: address,
      createdAt: DateTime.utc(2026, 12, 5),
    );
    return Result.ok(current!);
  }

  @override
  Future<Result<List<OrganizationMember>>> listOrganizationStaff() async =>
      const Result.ok([]);

  @override
  Future<Result<OrganizationMember>> addOrganizationStaff({
    required String email,
  }) async => Result.ok(
    OrganizationMember(
      profileId: 'u-2',
      email: email,
      createdAt: DateTime.utc(2026, 12, 5),
    ),
  );

  @override
  Future<Result<void>> removeOrganizationStaff({
    required String profileId,
  }) async =>
      const Result.ok(null);
}

class _FakeActivityRepo implements ActivityManagementRepository {
  final _activities = [
    ManagedActivity(
      id: 'act-1',
      organizationId: 'org-1',
      organizationName: 'Club des Lilas',
      organizationType: 'association',
      title: 'Atelier chant',
      description: 'Chorale conviviale',
      startsAt: DateTime.utc(2026, 12, 10, 14),
      endsAt: DateTime.utc(2026, 12, 10, 16),
      location: 'Salle polyvalente',
      capacity: 15,
      registeredCount: 2,
      theme: 'Chant',
      photos: const [],
      createdAt: DateTime.utc(2026, 12, 5),
    ),
  ];

  @override
  Future<Result<ManagedActivity>> addActivityPhoto({
    required String activityId,
    required String photoUrl,
  }) async => Result.ok(_activities.first);

  @override
  Future<Result<ManagedActivity>> uploadActivityPhoto({
    required String activityId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) async => Result.ok(_activities.first);

  @override
  Future<Result<ManagedActivity>> createActivity({
    required String organizationId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    int? capacity,
    required String theme,
    bool stepFree = false,
    bool companionWelcome = true,
  }) async => Result.ok(_activities.first);

  @override
  Future<Result<ManagedActivity>> updateActivity({
    required String activityId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    int? capacity,
    required String theme,
    required bool stepFree,
    required bool companionWelcome,
  }) async => Result.ok(_activities.first);

  @override
  Future<Result<ManagedActivity>> cancelActivity(String activityId) async =>
      Result.ok(_activities.first);

  @override
  Future<Result<CareRecipientSummary>> createQuickCareRecipient({
    required String fullName,
  }) async => Result.ok(CareRecipientSummary(id: 'cr-1', fullName: fullName));

  @override
  Future<Result<void>> deleteActivity(String activityId) async =>
      const Result.ok(null);

  @override
  Future<Result<List<ManagedActivity>>> listByOrganization(
    String organizationId,
  ) async => Result.ok(_activities);

  @override
  Future<Result<List<ManagedActivity>>> listCatalog({
    String? search,
    String? theme,
  }) async => Result.ok(_activities);

  @override
  Future<Result<List<CareRecipientSummary>>> listMyCareRecipients() async =>
      const Result.ok([]);

  @override
  Future<Result<List<RegistrationRecord>>> listMyRegistrations() async =>
      const Result.ok([]);

  @override
  Future<Result<List<RegistrationRecord>>> listRegistrationsForActivity(
    String activityId,
  ) async => const Result.ok([]);

  @override
  Future<Result<RegistrationRecord>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  }) async => throw UnimplementedError();

  @override
  Future<Result<RegistrationRecord>> respondToProposal({
    required RegistrationRecord registration,
    required bool accepted,
  }) async => throw UnimplementedError();

  @override
  Future<Result<RegistrationRecord>> markAttendance({
    required String registrationId,
    required AttendanceStatus attendance,
    String? note,
  }) async => throw UnimplementedError();
}

class _FakeNotifRepo implements NotificationRepository {
  @override
  Future<Result<List<AppNotification>>> listNotifications() async => Result.ok([
    AppNotification(
      id: 'n1',
      title: 'Rappel atelier',
      message: 'Atelier chant demain.',
      severity: NotificationSeverity.info,
      audience: NotificationAudience.family,
      createdAt: DateTime.utc(2026, 12, 5),
    ),
  ]);
}

class _FakeJournalRepo implements JournalRepository {
  @override
  Future<Result<JournalEntry>> createJournalEntry({
    required String ehpadId,
    required String careRecipientId,
    required String content,
    String? mood,
    String? meal,
    required DateTime entryDate,
  }) async => Result.ok(
    JournalEntry(
      id: 'e1',
      careRecipientId: careRecipientId,
      content: content,
      mood: mood,
      meal: meal,
      entryDate: entryDate,
      createdAt: DateTime.utc(2026, 12, 5),
    ),
  );

  @override
  Future<Result<List<EhpadResident>>> listEhpadResidents({
    required String ehpadId,
  }) async => const Result.ok([EhpadResident(id: 'cr-1', fullName: 'Robert')]);

  @override
  Future<Result<List<JournalEntry>>> listJournalEntries({
    required String careRecipientId,
  }) async => const Result.ok([]);
}

class _FakeOcrRepo implements OcrRepository {
  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async =>
      const Result.ok(OcrResult(text: 'Atelier chant\n20/12/2026 14h00'));
}

class _FakeWebRecorder implements AudioRecorder {
  StreamController<Uint8List>? _controller;

  @override
  Stream<Uint8List> get audio => _controller?.stream ?? const Stream.empty();

  @override
  Future<Result<void>> start() async {
    _controller = StreamController<Uint8List>.broadcast();
    return const Result.ok(null);
  }

  @override
  Future<void> stop() async {
    await _controller?.close();
    _controller = null;
  }
}

class _FakeWebTranscriber implements Transcriber {
  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async {
    await audio.drain<void>();
    return const Result.ok('Nouvelle dictée.');
  }
}

class _FakeRecapRepo implements RecapRepository {
  final List<MonthlyRecap> recaps = [
    MonthlyRecap(
      id: 'rec-1',
      careRecipientId: 'cr-1',
      periodMonth: '2026-11',
      storagePath: 'cr-1/2026-11.pdf',
      title: 'Carnet du mois de novembre 2026 : Simone',
      summaryStats: const RecapSummaryStats(
        activitiesCount: 2,
        attendedCount: 2,
      ),
      generatedAt: DateTime.utc(2026, 12, 1, 6),
    ),
  ];

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) async => const Result.ok([RecapResident(id: 'cr-1', fullName: 'Simone')]);

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) async => Result.ok(List.of(recaps));

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) async => Result.ok('https://storage.test/$storagePath');

  @override
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  }) async {
    final created = MonthlyRecap(
      id: 'rec-$periodMonth',
      careRecipientId: careRecipientId,
      periodMonth: periodMonth,
      storagePath: '$careRecipientId/$periodMonth.pdf',
      title:
          'Carnet du mois de ${formatFrenchPeriodMonth(periodMonth)} : Simone',
      summaryStats: const RecapSummaryStats(activitiesCount: 3),
      generatedAt: DateTime.utc(2026, 12, 6, 9),
    );
    recaps.insert(0, created);
    return Result.ok(created);
  }
}

class _FakePhoneRepo implements PhoneRepository {
  _FakePhoneRepo({this.savedPhone});

  String? savedPhone;
  bool failNextSave = false;

  @override
  Future<Result<String?>> myPhone() async => Result.ok(savedPhone);

  @override
  Future<Result<void>> updateMyPhone(String? phone) async {
    if (failNextSave) {
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Impossible d\'enregistrer le numéro. Vérifie ta connexion.',
        ),
      );
    }
    savedPhone = phone;
    return const Result.ok(null);
  }
}

Future<void> _pumpWebApp(
  WidgetTester tester,
  Size size, {
  Organization? initialOrg,
  OcrController? ocr,
  RecapController? recap,
  TextDictationController? dictation,
  MyPhoneUseCases? myPhone,
  bool login = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final auth = AuthController(AuthUseCases.fromRepository(_FakeAuthRepo()));
  await auth.init();

  final orgRepo = _FakeOrgRepo()..current = initialOrg;
  final orgs = OrganizationController(
    OrganizationsUseCases.fromRepository(orgRepo),
  );
  final acts = ActivitiesController(
    ActivitiesUseCases.fromRepository(_FakeActivityRepo()),
  );
  final notifs = NotificationsController(
    NotificationsUseCases.fromRepository(_FakeNotifRepo()),
  );
  final journal = EhpadJournalController(
    JournalUseCases.fromRepository(_FakeJournalRepo()),
  );

  await tester.pumpWidget(
    WebApp(
      auth: auth,
      organizations: orgs,
      activities: acts,
      notifications: notifs,
      journal: journal,
      recap: recap,
      ocr: ocr,
      dictation: dictation,
      myPhone: myPhone,
    ),
  );
  await tester.pumpAndSettle();

  expect(find.text('Connexion'), findsOneWidget);
  if (!login) return;
  await tester.enterText(
    find.widgetWithText(TextField, 'E-mail'),
    'sarah@example.test',
  );
  await tester.enterText(
    find.widgetWithText(TextField, 'Mot de passe'),
    'motdepasse1',
  );
  await tester.tap(find.text('Se connecter'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("les sélecteurs de date et d'heure parlent français, en 24 h", (
    tester,
  ) async {
    await _pumpWebApp(tester, const Size(1280, 800));
    final context = tester.element(find.byType(Scaffold).last);

    showDatePicker(
      context: context,
      initialDate: DateTime(2026, 12, 10),
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sélectionner une date'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    expect(find.text('Select date'), findsNothing);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 15, minute: 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sélectionner une heure'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('PM'), findsNothing);
  });

  testWidgets("la saisie au clavier de l'heure accepte 15 h", (tester) async {
    await _pumpWebApp(tester, const Size(1280, 800));
    final context = tester.element(find.byType(Scaffold).last);

    final picked = showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 14, minute: 0),
      initialEntryMode: TimePickerEntryMode.input,
    );
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.first, '15');
    await tester.enterText(fields.last, '00');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Veuillez indiquer une heure valide'), findsNothing);
    expect(await picked, const TimeOfDay(hour: 15, minute: 0));
  });

  testWidgets('la connexion montre le nom et le logo au-dessus des champs', (
    tester,
  ) async {
    await _pumpWebApp(tester, const Size(1280, 800), login: false);

    expect(find.text('Simone - Espace partenaire'), findsOneWidget);
    expect(tester.getSize(find.byType(AppLogo)).width, lessThanOrEqualTo(64));
    expect(
      tester.getTopLeft(find.byType(AppLogo)).dy,
      lessThan(tester.getTopLeft(find.widgetWithText(TextField, 'E-mail')).dy),
    );
  });

  testWidgets(
    'parcours partenaire desktop (1280 px), thème Simone et bascule des thèmes',
    (tester) async {
      await _pumpWebApp(tester, const Size(1280, 800));

      expect(find.text('Bienvenue Sarah'), findsOneWidget);
      expect(find.text('Suivi proche'), findsNothing);
      expect(find.text('Inscrire ma structure'), findsWidgets);

      Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
      expect(
        Theme.of(
          tester.element(find.byType(Scaffold).last),
        ).scaffoldBackgroundColor,
        const Color(0xFFF6F1E7),
      );
      expect(scaffold.body, isNotNull);
      // Le thème vient du design system partagé, en gabarit partenaire.
      final theme = Theme.of(tester.element(find.byType(Scaffold).last));
      expect(theme.extension<SimoneCouleurs>(), SimoneCouleurs.clair);
      expect(
        theme.filledButtonTheme.style?.minimumSize?.resolve({}),
        Size(0, SimoneTaille.partenaire.cible),
      );

      await tester.tap(find.byTooltip('Changer le thème'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thème sombre'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(
          tester.element(find.byType(Scaffold).last),
        ).scaffoldBackgroundColor,
        const Color(0xFF1A2321),
      );

      await tester.tap(find.byTooltip('Changer le thème'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contraste élevé'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(
          tester.element(find.byType(Scaffold).last),
        ).scaffoldBackgroundColor,
        const Color(0xFFFFFDF7),
      );

      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Rappel atelier'), findsOneWidget);

      await tester.tap(find.byTooltip('Se déconnecter'));
      await tester.pumpAndSettle();
      expect(find.text('Connexion'), findsOneWidget);
    },
  );

  testWidgets(
    'grand écran (1440 px) : en-tête sur papier avec le logo, contenu calé en haut',
    (tester) async {
      await _pumpWebApp(tester, const Size(1440, 900));

      final appBar = find.byType(AppBar);
      expect(
        find.descendant(of: appBar, matching: find.byType(AppLogo)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBar, matching: find.text('Simone')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBar, matching: find.text('Espace partenaire')),
        findsOneWidget,
      );
      // L'en-tête est posé sur le papier, pas sur une bande verte.
      final cs = Theme.of(tester.element(appBar)).colorScheme;
      final barMaterial = tester.widget<Material>(
        find.descendant(of: appBar, matching: find.byType(Material)).first,
      );
      expect(barMaterial.color, cs.surface);

      // Une page courte commence sous l'en-tête, elle ne flotte pas au milieu.
      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();
      final headerBottom = tester.getBottomLeft(appBar).dy;
      expect(
        tester.getTopLeft(find.text('Rappel atelier')).dy,
        lessThan(headerBottom + 160),
      );
    },
  );

  testWidgets(
    'rendu mobile navigateur (375 px) sans onglets famille ni débordement',
    (tester) async {
      await _pumpWebApp(tester, const Size(375, 812));

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Suivi proche'), findsNothing);
      expect(find.text('Inscrire ma structure'), findsWidgets);

      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Rappel atelier'), findsOneWidget);
    },
  );

  testWidgets(
    'affiche onglet Journal EHPAD uniquement pour une structure EHPAD',
    (tester) async {
      await _pumpWebApp(
        tester,
        const Size(1280, 800),
        initialOrg: Organization(
          id: 'ehpad-1',
          name: 'EHPAD des Ormes',
          type: OrganizationType.ehpad,
          address: '3 rue des Ormes, Lens',
          createdAt: DateTime.utc(2026, 12, 5),
        ),
      );

      expect(find.text('Journal EHPAD'), findsOneWidget);
      await tester.tap(find.text('Journal EHPAD'));
      await tester.pumpAndSettle();
      expect(find.text('Journal EHPAD : EHPAD des Ormes'), findsOneWidget);
    },
  );

  testWidgets('affiche Importer une affiche (OCR) quand OCR est configuré', (
    tester,
  ) async {
    final ocr = OcrController(OcrUseCases.fromRepository(_FakeOcrRepo()));
    await _pumpWebApp(
      tester,
      const Size(1280, 800),
      initialOrg: Organization(
        id: 'org-1',
        name: 'CCAS Lille',
        type: OrganizationType.ccas,
        address: '1 place Augustin Laurent, Lille',
        createdAt: DateTime.utc(2026, 12, 5),
      ),
      ocr: ocr,
    );

    expect(find.text('Importer une affiche (OCR)'), findsOneWidget);
  });

  testWidgets('masque Importer une affiche (OCR) quand OCR est null', (
    tester,
  ) async {
    await _pumpWebApp(
      tester,
      const Size(1280, 800),
      initialOrg: Organization(
        id: 'org-1',
        name: 'CCAS Lille',
        type: OrganizationType.ccas,
        address: '1 place Augustin Laurent, Lille',
        createdAt: DateTime.utc(2026, 12, 5),
      ),
      ocr: null,
    );

    expect(find.text('Importer une affiche (OCR)'), findsNothing);
  });

  testWidgets(
    'affiche Lire un document (OCR) dans le Journal EHPAD quand OCR est configuré',
    (tester) async {
      final ocr = OcrController(OcrUseCases.fromRepository(_FakeOcrRepo()));
      await _pumpWebApp(
        tester,
        const Size(1280, 800),
        initialOrg: Organization(
          id: 'ehpad-1',
          name: 'EHPAD des Ormes',
          type: OrganizationType.ehpad,
          address: '3 rue des Ormes, Lens',
          createdAt: DateTime.utc(2026, 12, 5),
        ),
        ocr: ocr,
      );

      expect(find.text('Journal EHPAD'), findsOneWidget);
      await tester.tap(find.text('Journal EHPAD'));
      await tester.pumpAndSettle();

      expect(find.text('Lire un document (OCR)'), findsOneWidget);
    },
  );
  testWidgets('affiche Carnets du mois pour un EHPAD et permet la génération', (
    tester,
  ) async {
    final recapRepo = _FakeRecapRepo();
    final recap = RecapController(
      RecapUseCases(
        listEhpadResidents: makeListEhpadRecapResidents(repository: recapRepo),
        listMonthlyRecaps: makeListMonthlyRecaps(repository: recapRepo),
        getRecapDownloadUrl: makeGetRecapDownloadUrl(repository: recapRepo),
        generateMonthlyRecap: makeGenerateMonthlyRecap(repository: recapRepo),
      ),
      now: () => DateTime.utc(2026, 12, 6),
    );

    await _pumpWebApp(
      tester,
      const Size(1280, 800),
      initialOrg: Organization(
        id: 'ehpad-1',
        name: 'EHPAD des Ormes',
        type: OrganizationType.ehpad,
        address: '3 rue des Ormes, Lens',
        createdAt: DateTime.utc(2026, 12, 5),
      ),
      recap: recap,
    );

    expect(find.text('Carnets du mois'), findsOneWidget);
    await tester.tap(find.text('Carnets du mois'));
    await tester.pumpAndSettle();

    expect(
      find.text('Carnet du mois de novembre 2026 : Simone'),
      findsOneWidget,
    );
    await tester.tap(find.text('Générer le carnet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Carnet du mois généré'), findsOneWidget);
  });

  testWidgets('affiche Dicter dans Journal EHPAD uniquement quand STT est configuré',
      (tester) async {
    final ehpad = Organization(
      id: 'ehpad-1',
      name: 'EHPAD des Ormes',
      type: OrganizationType.ehpad,
      address: '3 rue des Ormes, Lens',
      createdAt: DateTime.utc(2026, 12, 5),
    );
    final dictation = TextDictationController(
      recorder: _FakeWebRecorder(),
      transcribe: makeTranscribeText(transcriber: _FakeWebTranscriber()),
    );
    addTearDown(dictation.dispose);

    await _pumpWebApp(
      tester,
      const Size(1280, 800),
      initialOrg: ehpad,
      dictation: dictation,
    );
    await tester.tap(find.text('Publier une activité'));
    await tester.pumpAndSettle();
    expect(find.text('Dicter la description'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Journal EHPAD'));
    await tester.pumpAndSettle();
    expect(find.text('Dicter'), findsOneWidget);

    await _pumpWebApp(
      tester,
      const Size(1280, 800),
      initialOrg: ehpad,
      dictation: null,
    );
    await tester.tap(find.text('Publier une activité'));
    await tester.pumpAndSettle();
    expect(find.text('Dicter la description'), findsNothing);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Journal EHPAD'));
    await tester.pumpAndSettle();
    expect(find.text('Dicter'), findsNothing);
  });

  testWidgets('absence du bouton Mon profil quand myPhone est null', (
    tester,
  ) async {
    await _pumpWebApp(tester, const Size(1280, 800), myPhone: null);
    expect(find.text('Mon profil'), findsNothing);
  });

  testWidgets('affichage du numéro enregistré dans le dialogue Mon profil', (
    tester,
  ) async {
    final phoneRepo = _FakePhoneRepo(savedPhone: '0612345678');
    final myPhone = MyPhoneUseCases.fromRepository(phoneRepo);

    await _pumpWebApp(tester, const Size(1280, 800), myPhone: myPhone);

    expect(find.text('Mon profil'), findsOneWidget);
    await tester.tap(find.text('Mon profil'));
    await tester.pumpAndSettle();

    expect(find.text('Numéro actuel : 0612345678'), findsOneWidget);
    expect(find.widgetWithText(TextField, '0612345678'), findsOneWidget);
    expect(find.text('Enregistrer'), findsOneWidget);
    expect(find.text('Effacer'), findsOneWidget);
  });

  testWidgets(
    'enregistrement valide : le use case reçoit la valeur saisie et confirme',
    (tester) async {
      final phoneRepo = _FakePhoneRepo();
      final myPhone = MyPhoneUseCases.fromRepository(phoneRepo);

      await _pumpWebApp(tester, const Size(1280, 800), myPhone: myPhone);

      await tester.tap(find.text('Mon profil'));
      await tester.pumpAndSettle();

      expect(find.text('Aucun numéro enregistré.'), findsOneWidget);

      final phoneField = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );

      await tester.enterText(phoneField, '06 12 34 56 78');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(find.text('Ton numéro est enregistré.'), findsOneWidget);
      expect(phoneRepo.savedPhone, '0612345678');
      expect(find.text('Numéro actuel : 0612345678'), findsOneWidget);
    },
  );

  testWidgets('numéro invalide : message affiché et rien n\'est enregistré', (
    tester,
  ) async {
    final phoneRepo = _FakePhoneRepo(savedPhone: '0612345678');
    final myPhone = MyPhoneUseCases.fromRepository(phoneRepo);

    await _pumpWebApp(tester, const Size(1280, 800), myPhone: myPhone);

    await tester.tap(find.text('Mon profil'));
    await tester.pumpAndSettle();

    final phoneField = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );

    await tester.enterText(phoneField, '1234');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Écris un numéro de téléphone valide, par exemple 06 12 34 56 78 ou +33 6 12 34 56 78.',
      ),
      findsOneWidget,
    );
    expect(phoneRepo.savedPhone, '0612345678');
    expect(find.text('Numéro actuel : 0612345678'), findsOneWidget);
  });

  testWidgets('effacement : le use case reçoit la suppression et confirme', (
    tester,
  ) async {
    final phoneRepo = _FakePhoneRepo(savedPhone: '0612345678');
    final myPhone = MyPhoneUseCases.fromRepository(phoneRepo);

    await _pumpWebApp(tester, const Size(1280, 800), myPhone: myPhone);

    await tester.tap(find.text('Mon profil'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Effacer'));
    await tester.pumpAndSettle();

    expect(find.text('Ton numéro est effacé.'), findsOneWidget);
    expect(phoneRepo.savedPhone, isNull);
    expect(find.text('Aucun numéro enregistré.'), findsOneWidget);
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
    );
    expect(field.controller?.text, isEmpty);
  });

  testWidgets(
    'erreur réseau lors de l\'enregistrement : message clair sans trace technique',
    (tester) async {
      final phoneRepo = _FakePhoneRepo(savedPhone: '0612345678')
        ..failNextSave = true;
      final myPhone = MyPhoneUseCases.fromRepository(phoneRepo);

      await _pumpWebApp(tester, const Size(1280, 800), myPhone: myPhone);

      await tester.tap(find.text('Mon profil'));
      await tester.pumpAndSettle();

      final phoneField = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );

      await tester.enterText(phoneField, '06 99 88 77 66');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(
        find.text('Impossible d\'enregistrer le numéro. Vérifie ta connexion.'),
        findsOneWidget,
      );
      expect(phoneRepo.savedPhone, '0612345678');
    },
  );
}
