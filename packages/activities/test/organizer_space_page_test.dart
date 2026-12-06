import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_organizations/vca_organizations.dart';
import 'package:vca_shared/vca_shared.dart';

import 'activities_usecases_test.dart';

class _FakeOrgRepository implements OrganizationRepository {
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
  }) async =>
      Result.ok(
        OrganizationMember(
          profileId: 'u-2',
          email: email,
          createdAt: DateTime.utc(2026, 12, 5),
        ),
      );
}

void main() {
  testWidgets(
      'affiche le formulaire de structure puis permet de publier une activité',
      (tester) async {
    final orgRepo = _FakeOrgRepository();
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    final actRepo = FakeActivityRepository();
    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );

    expect(find.text('Inscrire ma structure'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nom de la structure'),
      'Club des Lilas',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Adresse'),
      '12 rue Nationale, Lille',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Inscrire ma structure'));
    await tester.pumpAndSettle();

    expect(find.text('Club des Lilas'), findsOneWidget);
    expect(find.text('Publier une activité'), findsOneWidget);

    await tester.tap(find.text('Publier une activité'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, "Titre de l'activité"),
      'Atelier chant',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Lieu'),
      'Salle polyvalente',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Publier'));
    await tester.pumpAndSettle();

    expect(find.text('Atelier chant'), findsOneWidget);
    expect(find.text('Inscrits et photos'), findsOneWidget);

    await tester.ensureVisible(find.text('Inscrits et photos'));
    await tester.tap(find.text('Inscrits et photos'));
    await tester.pumpAndSettle();
    expect(find.text('Inscrits'), findsOneWidget);

    await tester.tap(find.text('Photos'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Ou coller une adresse URL'),
      'https://example.test/chant.jpg',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    expect(actRepo.activities.single.photos, ['https://example.test/chant.jpg']);

    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('Supprimer'));
    await tester.tap(find.byTooltip('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune activité publiée pour le moment.'), findsOneWidget);
  });

  testWidgets('permet de pointer Venu / Pas venu et joindre un mot aux familles',
      (tester) async {
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'Club des Lilas',
        type: OrganizationType.association,
        address: '12 rue Nationale, Lille',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    final actRepo = FakeActivityRepository();
    await actRepo.createActivity(
      organizationId: 'org-1',
      title: 'Belote du mardi',
      description: 'Partie conviviale',
      startsAt: DateTime.utc(2026, 12, 10, 14),
      endsAt: DateTime.utc(2026, 12, 10, 16),
      location: 'Club des Lilas',
      capacity: 10,
      theme: 'Jeux',
    );
    actRepo.careRecipients.add(
      const CareRecipientSummary(id: 'cr-1', fullName: 'Robert'),
    );
    await actRepo.proposeActivity(activityId: 'act-1', careRecipientId: 'cr-1');

    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Inscrits et photos'));
    await tester.tap(find.text('Inscrits et photos'));
    await tester.pumpAndSettle();

    expect(find.text('Robert'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Mot aux familles (optionnel)'),
      'Très en forme',
    );
    await tester.tap(find.text('Venu'));
    await tester.pumpAndSettle();

    expect(find.text('Très en forme'), findsOneWidget);
    expect(actRepo.registrations.single.attendance, AttendanceStatus.venu);
    expect(actRepo.registrations.single.attendanceNote, 'Très en forme');

    await tester.tap(find.text('Pas venu'));
    await tester.pumpAndSettle();
    expect(actRepo.registrations.single.attendance, AttendanceStatus.pasVenu);
  });

  testWidgets(
      'gère les options plain-pied / accompagnant, édition et annulation',
      (tester) async {
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'CCAS Lyon 3e',
        type: OrganizationType.ccas,
        address: '1 rue Duguesclin, Lyon',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    final actRepo = FakeActivityRepository();
    await actRepo.createActivity(
      organizationId: 'org-1',
      title: 'Thé dansant',
      description: 'Orchestre',
      startsAt: DateTime.utc(2026, 12, 13, 15),
      endsAt: DateTime.utc(2026, 12, 13, 17),
      location: 'Salle des fêtes',
      capacity: 40,
      theme: 'Sortie',
    );
    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip("Modifier l'activité"));
    await tester.tap(find.byTooltip("Modifier l'activité"));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, "Titre de l'activité"),
      'Thé dansant du CCAS',
    );
    await tester.ensureVisible(find.text('Plain-pied, sans marche'));
    await tester.tap(find.text('Plain-pied, sans marche'));
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.text('Thé dansant du CCAS'), findsOneWidget);
    expect(find.text('Plain-pied, sans marche'), findsOneWidget);
    expect(actRepo.activities.single.stepFree, isTrue);

    await tester.ensureVisible(find.byTooltip("Annuler l'activité"));
    await tester.tap(find.byTooltip("Annuler l'activité"));
    await tester.pumpAndSettle();
    expect(find.text('Annulée'), findsOneWidget);
    expect(actRepo.activities.single.isCancelled, isTrue);
  });

  testWidgets('affiche le tableau de bord et filtre à venir / passées / annulées',
      (tester) async {
    final now = DateTime.now();
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'Mairie de Lille',
        type: OrganizationType.mairie,
        address: 'Place Augustin Laurent, Lille',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    final actRepo = FakeActivityRepository();
    actRepo.activities.addAll([
      ManagedActivity(
        id: 'act-future',
        organizationId: 'org-1',
        organizationName: 'Mairie de Lille',
        organizationType: 'mairie',
        title: 'Atelier mémoire',
        description: '',
        startsAt: now.add(const Duration(days: 3)),
        endsAt: now.add(const Duration(days: 3, hours: 2)),
        location: 'Salle Garibaldi',
        capacity: 12,
        registeredCount: 9,
        theme: 'Jeux',
        photos: const [],
        createdAt: now,
      ),
      ManagedActivity(
        id: 'act-past',
        organizationId: 'org-1',
        organizationName: 'Mairie de Lille',
        organizationType: 'mairie',
        title: 'Repas partagé',
        description: '',
        startsAt: now.subtract(const Duration(days: 5)),
        endsAt: now.subtract(const Duration(days: 5)).add(const Duration(hours: 2)),
        location: 'Mairie',
        capacity: 20,
        registeredCount: 14,
        theme: 'Sortie',
        photos: const [],
        createdAt: now.subtract(const Duration(days: 10)),
      ),
      ManagedActivity(
        id: 'act-cancelled',
        organizationId: 'org-1',
        organizationName: 'Mairie de Lille',
        organizationType: 'mairie',
        title: 'Sortie annulée',
        description: '',
        startsAt: now.add(const Duration(days: 7)),
        endsAt: now.add(const Duration(days: 7, hours: 2)),
        location: 'Parc',
        capacity: 10,
        registeredCount: 2,
        theme: 'Sortie',
        photos: const [],
        cancelledAt: now,
        createdAt: now,
      ),
    ]);

    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tableau de bord'), findsOneWidget);
    expect(find.text('9 inscrits sur 12'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsWidgets);

    await tester.tap(find.text('À venir (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Atelier mémoire'), findsOneWidget);
    expect(find.text('Repas partagé'), findsNothing);
    expect(find.text('Sortie annulée'), findsNothing);

    await tester.tap(find.text('Passées (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Repas partagé'), findsOneWidget);
    expect(find.text('Atelier mémoire'), findsNothing);

    await tester.tap(find.text('Annulées (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Sortie annulée'), findsOneWidget);
    expect(find.text('Atelier mémoire'), findsNothing);
  });

  testWidgets(
      'le tableau de bord compte tous les inscrits, même sans nombre de places',
      (tester) async {
    final now = DateTime.now();
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'Mairie de Lille',
        type: OrganizationType.mairie,
        address: 'Place Augustin Laurent, Lille',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    ManagedActivity activity(String id, String title, int? capacity, int registered) =>
        ManagedActivity(
          id: id,
          organizationId: 'org-1',
          organizationName: 'Mairie de Lille',
          organizationType: 'mairie',
          title: title,
          description: '',
          startsAt: now.add(const Duration(days: 3)),
          endsAt: now.add(const Duration(days: 3, hours: 2)),
          location: 'Salle',
          capacity: capacity,
          registeredCount: registered,
          theme: 'Jeux',
          photos: const [],
          createdAt: now,
        );

    final actRepo = FakeActivityRepository()
      ..activities.addAll([
        activity('a-1', 'Avec places', 10, 4),
        activity('a-2', 'Sans places', null, 6),
      ]);
    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 10 inscrits au total ; le taux de remplissage ne porte que sur l'activité à places.
    expect(find.text('Inscrits cumulés : 10 (4 sur 10 places, 40 %)'), findsOneWidget);
    // La carte sans places dit « 6 inscrits » et n'a pas de barre de remplissage.
    expect(find.text('6 inscrits'), findsOneWidget);
    expect(find.text('4 inscrits sur 10'), findsOneWidget);
    // Une barre pour le tableau de bord, une pour l'activité à places.
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
  });

  testWidgets(
        'le tableau de bord n affiche pas « sur 0 » sans aucune place connue',
      (tester) async {
    final now = DateTime.now();
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'Mairie de Lille',
        type: OrganizationType.mairie,
        address: 'Place Augustin Laurent, Lille',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();
    final actRepo = FakeActivityRepository()
      ..activities.add(
        ManagedActivity(
          id: 'a-1',
          organizationId: 'org-1',
          organizationName: 'Mairie de Lille',
          organizationType: 'mairie',
          title: 'Sans places',
          description: '',
          startsAt: now.add(const Duration(days: 3)),
          endsAt: now.add(const Duration(days: 3, hours: 2)),
          location: 'Salle',
          capacity: null,
          registeredCount: 5,
          theme: 'Jeux',
          photos: const [],
          createdAt: now,
        ),
      );
    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Inscrits cumulés : 5'), findsOneWidget);
    expect(find.textContaining('sur 0'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('permet de prévisualiser et importer un programme CSV en lot',
      (tester) async {
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'CCAS Lyon 3e',
        type: OrganizationType.ccas,
        address: '1 rue Duguesclin, Lyon',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    final actRepo = FakeActivityRepository();
    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Importer CSV'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Contenu CSV'),
      'titre;theme;debut;fin;lieu;places\n'
      'Gym douce;Sport doux;14/12/2026 10:00;14/12/2026 11:00;Gymnase;20\n'
      'Ligne invalide;Chant;14/12/2026 10:00;14/12/2026 11:00;Mairie;0',
    );
    await tester.tap(find.text("Analyser l'aperçu"));
    await tester.pumpAndSettle();

    expect(find.text('1 activité(s) prête(s), 1 erreur(s)'), findsOneWidget);
    expect(find.text('Gym douce (Sport doux)'), findsOneWidget);

    await tester.tap(find.text('Importer (1)'));
    await tester.pumpAndSettle();

    expect(find.text('1 activité(s) importée(s).'), findsOneWidget);
    expect(actRepo.activities.length, 1);
    expect(actRepo.activities.single.title, 'Gym douce');
  });

  testWidgets('ouvre la boîte de dialogue Équipe de la structure',
      (tester) async {
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'CCAS Lyon 3e',
        type: OrganizationType.ccas,
        address: '1 rue Duguesclin, Lyon',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    final actRepo = FakeActivityRepository();
    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Équipe'));
    await tester.pumpAndSettle();

    expect(find.text('Équipe de la structure'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text('Équipe de la structure'), findsNothing);
  });

  testWidgets(
      'importe une affiche par OCR puis pré-remplit et publie une activité',
      (tester) async {
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'CCAS Lyon 3e',
        type: OrganizationType.ccas,
        address: '1 rue Duguesclin, Lyon',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    final actRepo = FakeActivityRepository();
    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );
    final ocrCtrl = OcrController(
      OcrUseCases.fromRepository(_FakeOcrRepository()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
            ocrController: ocrCtrl,
            pickOcrImage: () async => const OcrImageInput(
              bytes: [1, 2, 3],
              fileName: 'affiche.png',
              contentType: 'image/png',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Importer une affiche (OCR)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choisir une image'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Utiliser ce texte'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Publier une activité'),
      ),
      findsOneWidget,
    );
    expect(find.text('Atelier peinture conviviale'), findsOneWidget);
    expect(find.text('Salle des Tilleuls, Lyon'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Publier'));
    await tester.tap(find.widgetWithText(FilledButton, 'Publier'));
    await tester.pumpAndSettle();

    expect(actRepo.activities.length, 1);
    expect(actRepo.activities.single.title, 'Atelier peinture conviviale');
    expect(actRepo.activities.single.location, 'Salle des Tilleuls, Lyon');
    expect(actRepo.activities.single.theme, 'Atelier créatif');
    expect(actRepo.activities.single.capacity, 18);
  });

  testWidgets(
      'permet un nombre de places vide, refuse 0 et affiche les infos importées en lecture seule',
      (tester) async {
    final orgRepo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-1',
        name: 'Mairie de Lens',
        type: OrganizationType.mairie,
        address: 'Place Jean Jaurès, Lens',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final orgCtrl = OrganizationController(
      OrganizationsUseCases.fromRepository(orgRepo),
    );
    await orgCtrl.load();

    final actRepo = FakeActivityRepository();
    actRepo.activities.add(
      ManagedActivity(
        id: 'act-imp',
        organizationId: 'org-1',
        organizationName: 'Mairie de Lens',
        organizationType: 'mairie',
        title: 'Repas des aînés',
        description: 'Inscription en mairie',
        startsAt: DateTime.utc(2026, 12, 20, 12),
        endsAt: DateTime.utc(2026, 12, 20, 15),
        location: 'Salle des fêtes',
        capacity: null,
        registeredCount: 3,
        theme: 'Repas et convivialité',
        photos: const [],
        priceType: 'payant',
        priceEur: 15,
        registrationUrl: 'https://mairie.test/inscrire',
        sourceUrl: 'https://mairie.test/agenda',
        createdAt: DateTime.utc(2026, 12, 5),
      ),
    );

    final actCtrl = ActivitiesController(
      ActivitiesUseCases.fromRepository(actRepo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizerSpacePage(
            organizationController: orgCtrl,
            activitiesController: actCtrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 inscrits'), findsOneWidget);
    expect(find.text('Places non communiquées'), findsOneWidget);
    expect(find.text('15 €'), findsOneWidget);

    await tester.ensureVisible(find.text('Inscrits et photos'));
    await tester.tap(find.text('Inscrits et photos'));
    await tester.pumpAndSettle();
    expect(find.text('Tarif : 15 €'), findsOneWidget);
    expect(find.text('Inscription : https://mairie.test/inscrire'), findsOneWidget);
    expect(find.text('Source : https://mairie.test/agenda'), findsOneWidget);

    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    // Édition d'une activité importée : conserve son thème et refuse 0 place.
    await tester.ensureVisible(find.byTooltip("Modifier l'activité"));
    await tester.tap(find.byTooltip("Modifier l'activité"));
    await tester.pumpAndSettle();

    expect(find.text('Repas et convivialité'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre de places (optionnel)'),
      '0',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(
          'Le nombre de places doit être compris entre 1 et 500.',
        ),
      ),
      findsOneWidget,
    );

    // Laisser le champ vide enregistre capacity == null.
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre de places (optionnel)'),
      '',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();
    expect(actRepo.activities.single.capacity, isNull);
  });
}

class _FakeOcrRepository implements OcrRepository {
  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async =>
      const Result.ok(
        OcrResult(
          text: 'Atelier peinture conviviale\n'
              'Le 20/12/2026 de 14h30 à 16h30\n'
              'Lieu : Salle des Tilleuls, Lyon\n'
              '18 places\n'
              'Matériel fourni.',
        ),
      );
}
