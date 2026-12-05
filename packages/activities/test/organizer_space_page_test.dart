import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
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
<<<<<<< HEAD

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

    await tester.tap(find.byTooltip("Annuler l'activité"));
    await tester.pumpAndSettle();
    expect(find.text('Annulée'), findsOneWidget);
    expect(actRepo.activities.single.isCancelled, isTrue);
  });
}
