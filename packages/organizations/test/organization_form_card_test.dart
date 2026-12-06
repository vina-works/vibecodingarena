import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_organizations/vca_organizations.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeOrgRepository implements OrganizationRepository {
  Organization? current;
  Result<Organization?>? nextGetResult;

  @override
  Future<Result<Organization?>> getMyOrganization() async =>
      nextGetResult ?? Result.ok(current);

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

  @override
  Future<Result<void>> removeOrganizationStaff({
    required String profileId,
  }) async =>
      const Result.ok(null);
}

void main() {
  testWidgets('le titre de la carte prend le titre du thème, comme les autres cartes', (
    tester,
  ) async {
    final ctrl = OrganizationController(
      OrganizationsUseCases.fromRepository(_FakeOrgRepository()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrganizationFormCard(controller: ctrl),
          ),
        ),
      ),
    );

    final title = find.byType(Text).first;
    expect(tester.widget<Text>(title).data, 'Inscrire ma structure');
    expect(
      tester.widget<Text>(title).style?.fontSize,
      Theme.of(tester.element(title)).textTheme.titleLarge!.fontSize,
    );
  });

  testWidgets('affiche une erreur et conserve les champs saisis', (tester) async {
    final repo = _FakeOrgRepository();
    final ctrl = OrganizationController(
      OrganizationsUseCases.fromRepository(repo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrganizationFormCard(controller: ctrl),
          ),
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Nom de la structure'),
      'A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Adresse'),
      '12 rue Nationale, Lille',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Inscrire ma structure'));
    await tester.pumpAndSettle();

    expect(
      find.text('Le nom de la structure doit faire entre 2 et 120 caractères.'),
      findsOneWidget,
    );
    expect(find.text('12 rue Nationale, Lille'), findsOneWidget);
  });

  testWidgets('enregistre une structure et affiche la confirmation',
      (tester) async {
    final repo = _FakeOrgRepository();
    final ctrl = OrganizationController(
      OrganizationsUseCases.fromRepository(repo),
    );
    Organization? savedOrg;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrganizationFormCard(
              controller: ctrl,
              onSaved: (org) => savedOrg = org,
            ),
          ),
        ),
      ),
    );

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

    expect(find.text('Structure enregistrée.'), findsOneWidget);
    expect(find.text('Modifier ma structure'), findsOneWidget);
    expect(savedOrg?.name, 'Club des Lilas');
  });
  testWidgets('affiche et conserve le type réel après chargement différé',
      (tester) async {
    final repo = _FakeOrgRepository()
      ..current = Organization(
        id: 'org-ehpad',
        name: 'Les Tilleuls',
        type: OrganizationType.ehpad,
        address: '8 rue du Parc, Lyon',
        createdAt: DateTime.utc(2026, 12, 5),
      );
    final ctrl = OrganizationController(
      OrganizationsUseCases.fromRepository(repo),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrganizationFormCard(controller: ctrl),
          ),
        ),
      ),
    );

    await ctrl.load();
    await tester.pumpAndSettle();

    final dropdown = tester.widget<DropdownButton<OrganizationType>>(
      find.byType(DropdownButton<OrganizationType>),
    );
    expect(dropdown.value, OrganizationType.ehpad);
    await tester.tap(
      find.widgetWithText(FilledButton, 'Enregistrer les modifications'),
    );
    await tester.pumpAndSettle();

    expect(repo.current?.type, OrganizationType.ehpad);
  });

  testWidgets('permet de changer le type, valider au clavier et changer de contrôleur',
      (tester) async {
    final repo1 = _FakeOrgRepository();
    final ctrl1 = OrganizationController(
      OrganizationsUseCases.fromRepository(repo1),
    );
    final repo2 = _FakeOrgRepository()
      ..nextGetResult = const Result.err(
        AppError(AppErrorCode.unexpected, 'Erreur chargement'),
      );
    final ctrl2 = OrganizationController(
      OrganizationsUseCases.fromRepository(repo2),
    );

    var activeCtrl = ctrl1;
    late StateSetter setHostState;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return SingleChildScrollView(
                child: OrganizationFormCard(controller: activeCtrl),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byType(DropdownButtonFormField<OrganizationType>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mairie').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nom de la structure'),
      'Mairie de Lens',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Adresse'),
      '1 place Jean Jaurès',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(repo1.current?.type, OrganizationType.mairie);
    expect(ctrl1.info, 'Structure enregistrée.');
    ctrl1.clearMessages();
    ctrl1.clearMessages();
    expect(ctrl1.info, isNull);

    setHostState(() => activeCtrl = ctrl2);
    await tester.pump();
    await ctrl2.load();
    await tester.pumpAndSettle();
    expect(find.text('Erreur chargement'), findsOneWidget);
  });
}
