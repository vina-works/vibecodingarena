import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/presentation/participant_photos_dialog.dart';
import 'package:vca_activities/vca_activities.dart';

import 'activities_usecases_test.dart';

void main() {
  testWidgets(
      'catalogue famille : propose une activité puis l\'aîné accepte et génère la tâche',
      (tester) async {
    final repo = FakeActivityRepository();
    await repo.createActivity(
      organizationId: 'org-1',
      title: 'Atelier chant',
      description: 'Chorale conviviale',
      startsAt: DateTime.utc(2026, 12, 10, 14),
      endsAt: DateTime.utc(2026, 12, 10, 16),
      location: 'Salle polyvalente',
      capacity: 12,
      theme: 'Chant',
    );
    await repo.addActivityPhoto(
      activityId: 'act-1',
      photoUrl: 'https://example.test/atelier.jpg',
    );
    await repo.createQuickCareRecipient(fullName: 'Simone');

    final ctrl = ActivitiesController(ActivitiesUseCases.fromRepository(repo));
    await ctrl.loadCatalog();
    await ctrl.loadFamilyData();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ActivitiesCatalogPage(controller: ctrl)),
      ),
    );

    expect(find.text('Atelier chant'), findsOneWidget);
    await tester.ensureVisible(find.text('Proposer à mon proche'));
    await tester.tap(find.text('Proposer à mon proche'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Envoyer la proposition'));
    await tester.pumpAndSettle();

    expect(
      find.text("Proposition envoyée. L'aîné garde le choix d'accepter."),
      findsOneWidget,
    );
    expect(ctrl.myRegistrations.single.status, RegistrationStatus.proposee);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FamilyRegistrationsPage(controller: ctrl)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("En attente de l'accord de Simone"), findsOneWidget);
    await tester.ensureVisible(find.text("L'aîné accepte"));
    await tester.tap(find.text("L'aîné accepte"));
    await tester.pumpAndSettle();

    expect(
      find.text('Tâche au planning : Accompagner Simone'),
      findsOneWidget,
    );
    expect(find.text('Voir les photos (1)'), findsOneWidget);
  });

  testWidgets('catalogue : une activité sans places reste proposable', (tester) async {
    final repo = FakeActivityRepository();
    repo.activities.add(
      ManagedActivity(
        id: 'act-sans-places',
        organizationId: 'org-1',
        organizationName: 'Office de tourisme',
        organizationType: 'office_tourisme',
        title: 'Marché de Noël',
        description: '',
        startsAt: DateTime.utc(2026, 12, 19, 9),
        endsAt: DateTime.utc(2026, 12, 19, 18),
        location: 'Place du marché',
        capacity: null,
        registeredCount: 0,
        theme: 'Sortie',
        photos: const [],
        createdAt: DateTime.utc(2026, 12, 5),
      ),
    );
    await repo.createQuickCareRecipient(fullName: 'Simone');

    final ctrl = ActivitiesController(ActivitiesUseCases.fromRepository(repo));
    await ctrl.loadCatalog();
    await ctrl.loadFamilyData();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ActivitiesCatalogPage(controller: ctrl)),
      ),
    );

    expect(find.text('Marché de Noël'), findsOneWidget);
    expect(find.text('Places non communiquées'), findsOneWidget);
    expect(find.textContaining('null'), findsNothing);
    await tester.ensureVisible(find.text('Proposer à mon proche'));
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Proposer à mon proche'),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('catalogue sans débordement en largeur mobile 375 px',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = FakeActivityRepository();
    await repo.createActivity(
      organizationId: 'org-1',
      title: 'Gym douce du matin pour les seniors du quartier',
      description: 'Séance adaptée et conviviale.',
      startsAt: DateTime.utc(2026, 12, 12, 10),
      endsAt: DateTime.utc(2026, 12, 12, 11),
      location: 'Maison de quartier',
      capacity: 10,
      theme: 'Sport doux',
    );

    final ctrl = ActivitiesController(ActivitiesUseCases.fromRepository(repo));
    await ctrl.loadCatalog();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ActivitiesCatalogPage(controller: ctrl)),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.text('Gym douce du matin pour les seniors du quartier'),
      findsOneWidget,
    );

    await tester.tap(find.text('Chant'));
    await tester.pumpAndSettle();
    expect(repo.lastTheme, 'Chant');

    await tester.tap(find.text('Tous'));
    await tester.pumpAndSettle();
    expect(repo.lastTheme, isNull);

    await tester.enterText(
      find.widgetWithText(TextField, 'Rechercher une activité ou un lieu'),
      'gym',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Chercher'));
    await tester.pumpAndSettle();
    expect(repo.lastSearch, 'gym');
  });

  testWidgets('galerie photos participants vide et non vide', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ParticipantPhotosDialog(
            activityTitle: 'Atelier',
            photos: [],
          ),
        ),
      ),
    );
    expect(
      find.text("Aucune photo publiée pour le moment par l'association."),
      findsOneWidget,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ParticipantPhotosDialog(
            activityTitle: 'Atelier',
            photos: ['data:image/png;base64,not_valid'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Photos : Atelier'), findsOneWidget);
  });

  testWidgets(
      'propositions : statuts en couleurs du thème (lisibles en sombre) et état vide qui guide',
      (tester) async {
    final repo = FakeActivityRepository();
    final ctrl = ActivitiesController(ActivitiesUseCases.fromRepository(repo));
    await ctrl.loadFamilyData();
    final dark = ThemeData(brightness: Brightness.dark, useMaterial3: true);

    await tester.pumpWidget(
      MaterialApp(
        theme: dark,
        home: Scaffold(body: FamilyRegistrationsPage(controller: ctrl)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.volunteer_activism_outlined), findsOneWidget);
    expect(
      find.text(
        'Aucune activité proposée pour le moment. Ouvre le catalogue pour choisir une activité adaptée à ton proche.',
      ),
      findsOneWidget,
    );
    final title = find.text('Propositions et accompagnements');
    expect(
      tester.widget<Text>(title).style?.fontSize,
      Theme.of(tester.element(title)).textTheme.titleLarge!.fontSize,
    );

    await repo.createQuickCareRecipient(fullName: 'Simone');
    await repo.proposeActivity(activityId: 'act-1', careRecipientId: 'cr-1');
    await ctrl.loadFamilyData();
    await tester.pumpAndSettle();

    final chip = tester.widget<Chip>(find.byType(Chip));
    expect(chip.backgroundColor, dark.colorScheme.secondaryContainer);
  });
}
