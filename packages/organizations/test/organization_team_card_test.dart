import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_organizations/vca_organizations.dart';

import 'organizations_usecases_test.dart';

void main() {
  testWidgets('affiche l\'équipe et permet d\'ajouter un collègue par e-mail',
      (tester) async {
    final repo = FakeOrganizationRepository()
      ..stored = Organization(
        id: 'org-1',
        name: 'CCAS Lille',
        type: OrganizationType.ccas,
        address: '1 place Augustin Laurent, Lille',
        createdAt: DateTime.utc(2026, 12, 5),
      )
      ..staff.add(
        OrganizationMember(
          profileId: 'u-1',
          displayName: 'Alice',
          email: 'alice@mairie.fr',
          photoPath: 'u-1/photo.jpg',
          photoUrl: 'https://storage.test/alice.jpg',
          createdAt: DateTime.utc(2026, 12, 5),
        ),
      )
      ..staff.add(
        OrganizationMember(
          profileId: 'u-2',
          displayName: 'Bob Martin',
          email: 'bob@mairie.fr',
          createdAt: DateTime.utc(2026, 12, 5),
        ),
      );

    final ctrl = OrganizationController(
      OrganizationsUseCases.fromRepository(repo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: OrganizationTeamCard(controller: ctrl),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Bob Martin'), findsOneWidget);
    expect(find.byType(CircleAvatar), findsNWidgets(2));
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('BM'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'E-mail du collègue'),
      'carol@mairie.fr',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();

    expect(find.text('carol@mairie.fr'), findsOneWidget);
    expect(find.text("Collègue a rejoint l'équipe."), findsOneWidget);
  });

  testWidgets('affiche liste vide et erreur de saisie invalide', (tester) async {
    final repo = FakeOrganizationRepository();
    final ctrl = OrganizationController(
      OrganizationsUseCases.fromRepository(repo),
    );
    await ctrl.load();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: OrganizationTeamCard(controller: ctrl),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aucun membre listé pour le moment.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'E-mail du collègue'),
      'invalide',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();

    expect(
      find.text('Saisis une adresse e-mail valide pour ajouter un collègue.'),
      findsOneWidget,
    );
  });
}
