import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

const _simone = CareRecipient(id: 'proche-1', fullName: 'Simone');

Widget _app(FakeCareRecipientRepository repo, List<String?> selected) => MaterialApp(
      home: Scaffold(
        body: CirclePage(
          onCareRecipientSelected: selected.add,
          listMyCareRecipients: makeListMyCareRecipients(repository: repo),
          createCareRecipient: makeCreateCareRecipient(repository: repo),
          listCircleMembers: makeListCircleMembers(repository: repo),
        ),
      ),
    );

void main() {
  testWidgets('affiche mes proches, et choisir un proche prévient l\'app', (tester) async {
    final selected = <String?>[];
    await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [_simone]), selected));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simone'));
    await tester.pump();

    expect(selected, ['proche-1']);
    expect(tester.widget<ListTile>(find.byType(ListTile)).selected, isTrue);
  });

  testWidgets('crée un proche : il apparaît, il est choisi, et un message le confirme', (tester) async {
    final repo = FakeCareRecipientRepository();
    final selected = <String?>[];
    await tester.pumpWidget(_app(repo, selected));
    await tester.pumpAndSettle();
    expect(find.text("Tu n'as pas encore de proche. Crée son cercle ci-dessous."), findsOneWidget);

    await tester.enterText(find.byType(TextField), ' Simone ');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(repo.lastFullName, 'Simone');
    expect(find.widgetWithText(ListTile, 'Simone'), findsOneWidget);
    expect(find.text('Le cercle de Simone est créé.'), findsOneWidget);
    expect(selected, ['proche-1']);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  testWidgets('refuse un nom vide avec un message, sans rien créer', (tester) async {
    final repo = FakeCareRecipientRepository();
    final selected = <String?>[];
    await tester.pumpWidget(_app(repo, selected));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(find.text('Écris le nom de ton proche.'), findsOneWidget);
    expect(repo.createCalls, 0);
    expect(selected, isEmpty);
  });

  testWidgets('erreur de création : la phrase, le nom gardé, et la liste rechargée', (tester) async {
    final repo = FakeCareRecipientRepository();
    await tester.pumpWidget(_app(repo, []));
    await tester.pumpAndSettle();

    // Création à moitié faite : la personne aidée existe, la réponse est une erreur.
    repo.careRecipients.add(_simone);
    repo.createError = const AppError(AppErrorCode.unexpected, 'Ne le recrée pas.');
    await tester.enterText(find.byType(TextField), 'Simone');
    await tester.tap(find.text('Créer le cercle'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ListTile, 'Simone'), findsOneWidget);
    expect(find.text('Ne le recrée pas.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Simone');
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
}
