import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/entities/phone_sharing.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_circle/src/domain/usecases/update_care_recipient_city.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';
import 'package:vca_circle/src/presentation/sos_phone_section.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

const _simone = CareRecipient(id: 'proche-1', fullName: 'Simone');
const _marcel = CareRecipient(id: 'proche-2', fullName: 'Marcel', city: 'Lille');

final _nameField = find.widgetWithText(TextField, 'Nom de ton proche');
final _newCityField = find.widgetWithText(TextField, 'Ville de ton proche (facultatif)');
final _cityField = find.widgetWithText(TextField, 'Ville de ton proche');

/// Compte les chargements des membres, pour voir une section recréée.
class _CountingRepository extends FakeCareRecipientRepository {
  _CountingRepository({super.careRecipients});

  int membersCalls = 0;

  @override
  Future<Result<List<CircleMember>>> listCircleMembers({required String careRecipientId}) {
    membersCalls++;
    return super.listCircleMembers(careRecipientId: careRecipientId);
  }
}

String _text(WidgetTester tester, Finder field) => tester.widget<TextField>(field).controller!.text;

Widget _app(FakeCareRecipientRepository repo, List<String?> selected) => MaterialApp(
      home: Scaffold(
        body: CirclePage(
          onCareRecipientSelected: selected.add,
          listMyCareRecipients: makeListMyCareRecipients(repository: repo),
          createCareRecipient: makeCreateCareRecipient(repository: repo),
          listCircleMembers: makeListCircleMembers(repository: repo),
          updateCareRecipientCity: makeUpdateCareRecipientCity(repository: repo),
        ),
      ),
    );

Future<void> _openAddSheet(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FloatingActionButton, 'Ajouter un proche'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('le bouton flottant ajoute un autre proche depuis un panneau', (tester) async {
    tester.view.physicalSize = const Size(400, 845);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selected = <String?>[];
    final repo = FakeCareRecipientRepository(careRecipients: [_simone]);
    await tester.pumpWidget(_app(repo, selected));
    await tester.pumpAndSettle();
    expect(_nameField, findsNothing);

    await _openAddSheet(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.enterText(_nameField, 'Marcel');
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    final confirm = find.text('Créer le cercle');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.widgetWithText(ListTile, 'Marcel'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Simone'), findsOneWidget);
    expect(selected, ['proche-1', 'proche-2']);
  });

  testWidgets("fermer le panneau garde le proche affiché et n'ajoute rien", (tester) async {
    final selected = <String?>[];
    final repo = FakeCareRecipientRepository(careRecipients: [_simone]);
    await tester.pumpWidget(_app(repo, selected));
    await tester.pumpAndSettle();
    await _openAddSheet(tester);
    await tester.enterText(_nameField, 'Marcel');
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();

    expect(_nameField, findsNothing);
    expect(repo.createCalls, 0);
    expect(selected, ['proche-1']);
    await _openAddSheet(tester);
    expect(_text(tester, _nameField), isEmpty);
  });

  testWidgets('affiche mes proches, et choisir un proche prévient l\'app', (tester) async {
    final selected = <String?>[];
    await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [_simone, _marcel]), selected));
    await tester.pumpAndSettle();
    expect(selected, isEmpty);

    await tester.tap(find.text('Simone'));
    await tester.pump();

    expect(selected, ['proche-1']);
    expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Simone')).selected, isTrue);
  });

  testWidgets("avec un seul proche, il est choisi tout de suite", (tester) async {
    final selected = <String?>[];
    await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [_simone]), selected));
    await tester.pumpAndSettle();

    expect(selected, ['proche-1']);
    expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Simone')).selected, isTrue);
  });

  testWidgets('crée un proche : il apparaît, il est choisi, et un message le confirme', (tester) async {
    final repo = FakeCareRecipientRepository();
    final selected = <String?>[];
    await tester.pumpWidget(_app(repo, selected));
    await tester.pumpAndSettle();
    expect(find.textContaining("Tu n’as pas encore de proche."), findsOneWidget);

    await _openAddSheet(tester);
    await tester.enterText(_nameField, ' Simone ');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(repo.lastFullName, 'Simone');
    expect(repo.lastCity, isNull);
    expect(find.widgetWithText(ListTile, 'Simone'), findsOneWidget);
    expect(find.text('Le cercle de Simone est créé.'), findsOneWidget);
    expect(selected, ['proche-1']);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('crée un proche avec sa ville : elle est enregistrée et montrée', (tester) async {
    final repo = FakeCareRecipientRepository();
    await tester.pumpWidget(_app(repo, []));
    await tester.pumpAndSettle();

    await _openAddSheet(tester);
    await tester.enterText(_nameField, 'Simone');
    await tester.enterText(_newCityField, ' Arras ');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(repo.lastCity, 'Arras');
    expect(find.descendant(of: find.widgetWithText(ListTile, 'Simone'), matching: find.text('Arras')), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(_text(tester, _cityField), 'Arras');
  });

  testWidgets('refuse une ville trop courte à la création, en gardant ce qui est saisi', (tester) async {
    final repo = FakeCareRecipientRepository();
    await tester.pumpWidget(_app(repo, []));
    await tester.pumpAndSettle();

    await _openAddSheet(tester);
    await tester.enterText(_nameField, 'Simone');
    await tester.enterText(_newCityField, 'A');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(find.text('La ville de ton proche fait entre 2 et 100 caractères.'), findsOneWidget);
    expect(repo.createCalls, 0);
    expect(_text(tester, _nameField), 'Simone');
    expect(_text(tester, _newCityField), 'A');
  });

  testWidgets('refuse un nom vide avec un message, sans rien créer', (tester) async {
    final repo = FakeCareRecipientRepository();
    final selected = <String?>[];
    await tester.pumpWidget(_app(repo, selected));
    await tester.pumpAndSettle();

    await _openAddSheet(tester);
    await tester.enterText(_nameField, '   ');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(find.text('Écris le nom de ton proche.'), findsOneWidget);
    expect(repo.createCalls, 0);
    expect(selected, isEmpty);
  });

  testWidgets("le message « Écris le nom » disparaît dès qu'on écrit le nom", (tester) async {
    final repo = FakeCareRecipientRepository();
    await tester.pumpWidget(_app(repo, []));
    await tester.pumpAndSettle();

    await _openAddSheet(tester);
    await tester.enterText(_nameField, '   ');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();
    expect(find.text('Écris le nom de ton proche.'), findsOneWidget);

    await tester.enterText(_nameField, 'Simone');
    await tester.pump();

    expect(find.text('Écris le nom de ton proche.'), findsNothing);
  });

  testWidgets('erreur de création : la phrase, le nom gardé, et la liste rechargée', (tester) async {
    // Assez haut pour que toute la page soit construite, y compris les sections
    // du proche que la liste rechargée choisit toute seule.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeCareRecipientRepository();
    await tester.pumpWidget(_app(repo, []));
    await tester.pumpAndSettle();

    // Création à moitié faite : la personne aidée existe, la réponse est une erreur.
    repo.careRecipients.add(_simone);
    repo.createError = const AppError(AppErrorCode.unexpected, 'Ne le recrée pas.');
    await _openAddSheet(tester);
    await tester.enterText(_nameField, 'Simone');
    await tester.enterText(_newCityField, 'Arras');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ListTile, 'Simone'), findsOneWidget);
    expect(find.text('Ne le recrée pas.'), findsOneWidget);
    expect(_text(tester, _nameField), 'Simone');
    expect(_text(tester, _newCityField), 'Arras');
  });

  group('ville du proche choisi', () {
    testWidgets('pas de champ de ville tant qu\'aucun proche n\'est choisi', (tester) async {
      await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [_marcel, _simone]), []));
      await tester.pumpAndSettle();

      expect(_cityField, findsNothing);
    });

    testWidgets('modifie la ville : enregistrée, confirmée, et montrée dans la liste', (tester) async {
      final repo = FakeCareRecipientRepository(careRecipients: [_marcel]);
      await tester.pumpWidget(_app(repo, []));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();
      expect(_text(tester, _cityField), 'Lille');

      await tester.enterText(_cityField, ' Roubaix ');
      await tester.tap(find.text('Enregistrer la ville'));
      await tester.pumpAndSettle();

      expect(repo.lastUpdateCareRecipientId, 'proche-2');
      expect(repo.lastCity, 'Roubaix');
      expect(find.text('Ville enregistrée.'), findsOneWidget);
      expect(_text(tester, _cityField), 'Roubaix');
      expect(find.descendant(of: find.widgetWithText(ListTile, 'Marcel'), matching: find.text('Roubaix')), findsOneWidget);
    });

    testWidgets('vider le champ efface la ville', (tester) async {
      final repo = FakeCareRecipientRepository(careRecipients: [_marcel]);
      await tester.pumpWidget(_app(repo, []));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();

      await tester.enterText(_cityField, '');
      await tester.tap(find.text('Enregistrer la ville'));
      await tester.pumpAndSettle();

      expect(repo.updateCityCalls, 1);
      expect(repo.lastCity, isNull);
      expect(find.text('Ville effacée.'), findsOneWidget);
      expect(find.descendant(of: find.widgetWithText(ListTile, 'Marcel'), matching: find.text('Lille')), findsNothing);
    });

    testWidgets('une ville trop courte est refusée avec un message, sans appel', (tester) async {
      final repo = FakeCareRecipientRepository(careRecipients: [_marcel]);
      await tester.pumpWidget(_app(repo, []));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();

      await tester.enterText(_cityField, 'L');
      await tester.tap(find.text('Enregistrer la ville'));
      await tester.pumpAndSettle();

      expect(find.text('La ville de ton proche fait entre 2 et 100 caractères.'), findsOneWidget);
      expect(repo.updateCityCalls, 0);
      expect(_text(tester, _cityField), 'L');
    });

    testWidgets('une erreur de la base s\'affiche en phrase et garde la saisie', (tester) async {
      final repo = FakeCareRecipientRepository(
        careRecipients: [_marcel],
        updateCityError: const AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça."),
      );
      await tester.pumpWidget(_app(repo, []));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();

      await tester.enterText(_cityField, 'Roubaix');
      await tester.tap(find.text('Enregistrer la ville'));
      await tester.pumpAndSettle();

      expect(find.text("Tu n'as pas le droit de faire ça."), findsOneWidget);
      expect(find.text('Ville enregistrée.'), findsNothing);
      expect(_text(tester, _cityField), 'Roubaix');
    });

    testWidgets('reconstruire la page garde la saisie et ne recharge pas les membres', (tester) async {
      final repo = _CountingRepository(careRecipients: [_marcel]);
      await tester.pumpWidget(_app(repo, []));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();
      expect(repo.membersCalls, 1);

      await tester.enterText(_cityField, 'Brouillon');
      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();

      expect(_text(tester, _cityField), 'Brouillon');
      expect(repo.membersCalls, 1);

      await tester.tap(find.text('Enregistrer la ville'));
      await tester.pumpAndSettle();
      expect(repo.membersCalls, 1);
    });

    testWidgets('la section dit de quel proche est la ville', (tester) async {
      await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [_marcel]), []));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();

      expect(find.text('La ville de Marcel'), findsOneWidget);
    });

    testWidgets('changer de proche repart de la ville enregistrée', (tester) async {
      final repo = FakeCareRecipientRepository(careRecipients: [_simone, _marcel]);
      await tester.pumpWidget(_app(repo, []));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();
      await tester.enterText(_cityField, 'Brouillon');
      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();

      expect(_text(tester, _cityField), isEmpty);
    });
  });

  testWidgets('montre le chargement, puis l\'erreur en phrase, et réessaie', (tester) async {
    var answer = Completer<Result<List<CareRecipient>>>();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CirclePage(
          onCareRecipientSelected: (_) {},
          listMyCareRecipients: () => answer.future,
          createCareRecipient: makeCreateCareRecipient(repository: FakeCareRecipientRepository()),
          listCircleMembers: makeListCircleMembers(repository: FakeCareRecipientRepository()),
        ),
      ),
    ));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.err(
      AppError(AppErrorCode.unexpected, "Tes proches n'ont pas pu se charger. Réessaie."),
    ));
    await tester.pumpAndSettle();
    expect(find.text("Tes proches n'ont pas pu se charger. Réessaie."), findsOneWidget);

    answer = Completer();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.ok([_simone]));
    await tester.pumpAndSettle();
    expect(find.text('Simone'), findsOneWidget);
  });

  testWidgets("le réglage du bouton SOS s'affiche pour le proche choisi", (tester) async {
    final asked = <String>[];
    // Deux proches : avec un seul, la page le choisit d'office (#210) et le réglage
    // s'affiche avant tout choix.
    final repo = FakeCareRecipientRepository(careRecipients: [_simone, _marcel]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CirclePage(
          onCareRecipientSelected: (_) {},
          listMyCareRecipients: makeListMyCareRecipients(repository: repo),
          createCareRecipient: makeCreateCareRecipient(repository: repo),
          listCircleMembers: makeListCircleMembers(repository: repo),
          sosPhone: SosPhoneAccess(
            getMyPhone: () async => const Result.ok('0612345678'),
            updateMyPhone: (_) async => const Result.ok(null),
            getMyPhoneSharing: ({required careRecipientId}) async {
              asked.add(careRecipientId);
              return const Result.ok(PhoneSharing(isPrincipal: true, shared: false));
            },
            setPhoneSharedWithElder: ({required careRecipientId, required shared}) async => const Result.ok(null),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Bouton SOS de Simone'), findsNothing);

    await tester.tap(find.text('Simone'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Bouton SOS de Simone'), 200, scrollable: find.byType(Scrollable).first);

    expect(find.text('Bouton SOS de Simone'), findsOneWidget);
    expect(asked, ['proche-1']);
  });

  testWidgets('changer de proche recharge le bouton SOS pour son cercle', (tester) async {
    final asked = <String>[];
    final repo = FakeCareRecipientRepository(careRecipients: [_simone, _marcel]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CirclePage(
          onCareRecipientSelected: (_) {},
          listMyCareRecipients: makeListMyCareRecipients(repository: repo),
          createCareRecipient: makeCreateCareRecipient(repository: repo),
          listCircleMembers: makeListCircleMembers(repository: repo),
          sosPhone: SosPhoneAccess(
            getMyPhone: () async => const Result.ok(null),
            updateMyPhone: (_) async => const Result.ok(null),
            getMyPhoneSharing: ({required careRecipientId}) async {
              asked.add(careRecipientId);
              return Result.ok(PhoneSharing(isPrincipal: true, shared: careRecipientId == 'proche-1'));
            },
            setPhoneSharedWithElder: ({required careRecipientId, required shared}) async => const Result.ok(null),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcel'));
    await tester.pumpAndSettle();
    final title = find.text('Bouton SOS de Marcel');
    await tester.scrollUntilVisible(title, 200, scrollable: find.byType(Scrollable).first);

    expect(asked, ['proche-1', 'proche-2']);
    expect(find.text('Bouton SOS de Simone'), findsNothing);
    final toggle = find.widgetWithText(SwitchListTile, "Marcel peut m'appeler avec le bouton SOS");
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
  });
}
