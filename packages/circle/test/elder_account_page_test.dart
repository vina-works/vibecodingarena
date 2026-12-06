import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/create_elder_account.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';
import 'package:vca_circle/src/presentation/elder_account_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';
import 'fake_elder_account_repository.dart';

const _button = 'Créer son compte Aîné';

/// L'accueil du cercle, Simone choisie : p1 est son principal, p2 un simple membre.
Future<FakeCareRecipientRepository> _circle(
  WidgetTester tester,
  String currentProfileId, {
  bool hasElderAccount = false,
  FakeElderAccountRepository? elderAccounts,
}) async {
  final repo = FakeCareRecipientRepository(
      careRecipients: [CareRecipient(id: 'proche-1', fullName: 'Simone', hasElderAccount: hasElderAccount)])
    ..circleMembers['proche-1'] = [
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Yann'),
      CircleMember(id: 'm2', profileId: 'p2', role: CircleMemberRole.membre, joinedAt: _joined, displayName: 'Bruno'),
    ];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: CirclePage(
        onCareRecipientSelected: (_) {},
        listMyCareRecipients: makeListMyCareRecipients(repository: repo),
        createCareRecipient: makeCreateCareRecipient(repository: repo),
        listCircleMembers: makeListCircleMembers(repository: repo),
        currentProfileId: currentProfileId,
        createElderAccount: makeCreateElderAccount(repository: elderAccounts ?? FakeElderAccountRepository()),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Simone'));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _page(WidgetTester tester, CreateElderAccount create) => tester.pumpWidget(MaterialApp(
      home: ElderAccountPage(careRecipientId: 'proche-1', careRecipientName: 'Simone', createElderAccount: create),
    ));

final _email = find.widgetWithText(TextField, 'Adresse e-mail de ton proche');
final _password = find.widgetWithText(TextField, 'Mot de passe à lui transmettre');
final _submit = find.widgetWithText(FilledButton, 'Créer le compte');

Future<void> _fill(WidgetTester tester, {String email = 'simone@exemple.fr'}) async {
  await tester.enterText(_email, email);
  await tester.enterText(_password, 'secret12');
}

String _text(WidgetTester tester, Finder field) => tester.widget<TextField>(field).controller!.text;

final _joined = DateTime.utc(2026, 11);

const _taken = AppError(AppErrorCode.conflict, 'Cet e-mail est déjà pris.');

void main() {
  testWidgets("l'aidant principal voit le bouton, qui ouvre le formulaire", (tester) async {
    await _circle(tester, 'p1');
    await tester.tap(find.text(_button));
    await tester.pumpAndSettle();
    expect(find.byType(ElderAccountPage), findsOneWidget);
  });

  testWidgets('le bouton disparaît quand la personne aidée a déjà un compte Aîné', (tester) async {
    await _circle(tester, 'p1', hasElderAccount: true);
    expect(find.text('Yann'), findsOneWidget);
    expect(find.text(_button), findsNothing);
  });

  testWidgets('le bouton disparaît dès que le compte est créé, et la liste des proches est rechargée', (tester) async {
    final elderAccounts = FakeElderAccountRepository();
    final repo = await _circle(tester, 'p1', elderAccounts: elderAccounts);
    expect(repo.listCalls, 1);
    await tester.tap(find.text(_button));
    await tester.pumpAndSettle();
    await _fill(tester);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Fermer'));
    await tester.pumpAndSettle();
    expect(elderAccounts.calls, 1);
    expect(repo.listCalls, 2);
    expect(find.text('Yann'), findsOneWidget);
    expect(find.text(_button), findsNothing);
  });

  testWidgets("un compte refusé laisse le bouton : rien n'a été créé", (tester) async {
    final elderAccounts = FakeElderAccountRepository()..error = _taken;
    await _circle(tester, 'p1', elderAccounts: elderAccounts);
    await tester.tap(find.text(_button));
    await tester.pumpAndSettle();
    await _fill(tester);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(_button), findsOneWidget);
  });

  testWidgets('un simple membre ne voit pas le bouton, même quand le cercle a un principal', (tester) async {
    await _circle(tester, 'p2');
    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text(_button), findsNothing);
  });

  testWidgets('mot de passe masqué sauf à la demande ; un formulaire invalide ne part pas', (tester) async {
    final repo = FakeElderAccountRepository();
    await _page(tester, makeCreateElderAccount(repository: repo));
    expect(tester.widget<TextField>(_password).obscureText, isTrue);
    await tester.tap(find.byTooltip('Afficher le mot de passe'));
    await tester.pump();
    expect(tester.widget<TextField>(_password).obscureText, isFalse);
    expect(find.byTooltip('Masquer le mot de passe'), findsOneWidget);
    await _fill(tester, email: 'simone');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(find.text(invalidElderEmailError.message), findsOneWidget);
    expect(_text(tester, _email), 'simone');
    expect(repo.calls, 0);
  });

  testWidgets('le mot de passe est de nouveau masqué après un envoi', (tester) async {
    await _page(tester, makeCreateElderAccount(repository: FakeElderAccountRepository()..error = _taken));
    await tester.tap(find.byTooltip('Afficher le mot de passe'));
    await tester.pump();
    await _fill(tester);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_password).obscureText, isTrue);
    expect(find.byTooltip('Afficher le mot de passe'), findsOneWidget);
  });

  testWidgets("aucun indice d'autofill : le trousseau de l'aidant ne retient pas les identifiants de l'Aîné",
      (tester) async {
    await _page(tester, makeCreateElderAccount(repository: FakeElderAccountRepository()));
    // `null` et non la liste vide par défaut : seul `null` sort le champ de l'autofill.
    expect(tester.widget<TextField>(_email).autofillHints, isNull);
    expect(tester.widget<TextField>(_password).autofillHints, isNull);
    expect(find.byType(AutofillGroup), findsNothing);
  });

  testWidgets("désactivé pendant l'envoi, puis un succès rappelle de transmettre les identifiants", (tester) async {
    final answer = Completer<Result<String>>();
    final sent = <(String, String, String)>[];
    await _page(tester, ({required careRecipientId, required email, required password}) {
      sent.add((careRecipientId, email, password));
      return answer.future;
    });
    await _fill(tester);
    await tester.tap(_submit);
    await tester.pump();
    expect(tester.widget<FilledButton>(_submit).onPressed, isNull);
    expect(tester.widget<TextField>(_password).enabled, isFalse);
    await tester.tap(_submit);
    expect(sent, [('proche-1', 'simone@exemple.fr', 'secret12')]);
    answer.complete(const Result.ok('compte-1'));
    await tester.pumpAndSettle();
    expect(
      find.text('Le compte Aîné de Simone est créé. Transmets-lui son adresse e-mail et son mot de passe.'),
      findsOneWidget,
    );
    expect(find.text('secret12'), findsNothing);
    expect(_submit, findsNothing);
  });

  for (final error in const [
    AppError(AppErrorCode.validation, "Vérifie l'adresse e-mail et le mot de passe."),
    AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.'),
    AppError(AppErrorCode.forbidden, "Seul l'aidant principal peut créer le compte Aîné."),
    AppError(AppErrorCode.conflict, 'Cet e-mail est déjà pris.'),
  ]) {
    testWidgets('erreur ${error.code.name} : la phrase, l\'e-mail gardé, le mot de passe effacé', (tester) async {
      await _page(tester, makeCreateElderAccount(repository: FakeElderAccountRepository()..error = error));
      await _fill(tester);
      await tester.tap(_submit);
      await tester.pumpAndSettle();
      expect(find.text(error.message), findsOneWidget);
      expect((_text(tester, _email), _text(tester, _password)), ('simone@exemple.fr', ''));
    });
  }

  testWidgets("quitter la page pendant l'envoi ne casse rien quand la réponse arrive", (tester) async {
    final answer = Completer<Result<String>>();
    await _page(tester, ({required careRecipientId, required email, required password}) => answer.future);
    await _fill(tester);
    await tester.tap(_submit);
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    answer.complete(const Result.err(AppError(AppErrorCode.conflict, 'Déjà pris.')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
