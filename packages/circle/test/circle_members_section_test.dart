import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_circle/src/presentation/circle_members_section.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

const _simone = CareRecipient(id: 'proche-1', fullName: 'Simone');
const _marcel = CareRecipient(id: 'proche-2', fullName: 'Marcel');
const _membersError = AppError(AppErrorCode.unexpected, "Les membres du cercle n'ont pas pu se charger. Réessaie.");

Widget _page(FakeCareRecipientRepository repo) => MaterialApp(
      home: Scaffold(
        body: CirclePage(
          onCareRecipientSelected: (_) {},
          listMyCareRecipients: makeListMyCareRecipients(repository: repo),
          createCareRecipient: makeCreateCareRecipient(repository: repo),
          listCircleMembers: makeListCircleMembers(repository: repo),
        ),
      ),
    );

Widget _section(ListCircleMembers listCircleMembers) => MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          CircleMembersSection(
            careRecipientId: 'proche-1',
            careRecipientName: 'Simone',
            listCircleMembers: listCircleMembers,
          ),
        ]),
      ),
    );

/// Le texte de fin de ligne (le rôle) de la ligne qui porte [title].
String _roleOf(WidgetTester tester, String title) =>
    (tester.widget<ListTile>(find.widgetWithText(ListTile, title)).trailing! as Text).data!;

void main() {
  testWidgets('choisir un proche montre les membres de son cercle, nom et rôle, le principal en premier',
      (tester) async {
    final repo = FakeCareRecipientRepository(careRecipients: [_simone]);
    repo.circleMembers['proche-1'] = [
      const CircleMember(id: 'm2', profileId: 'p2', role: CircleMemberRole.membre, fullName: 'Bruno'),
      const CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, fullName: 'Yann'),
    ];
    await tester.pumpWidget(_page(repo));
    await tester.pumpAndSettle();
    expect(find.text('Le cercle de Simone'), findsNothing);

    await tester.tap(find.text('Simone'));
    await tester.pumpAndSettle();

    expect(repo.lastMembersCareRecipientId, 'proche-1');
    expect(find.text('Le cercle de Simone'), findsOneWidget);
    expect(_roleOf(tester, 'Yann'), 'Principal');
    expect(_roleOf(tester, 'Bruno'), 'Membre');
    expect(tester.getTopLeft(find.text('Yann')).dy, lessThan(tester.getTopLeft(find.text('Bruno')).dy));
  });

  testWidgets('changer de proche recharge les membres du nouveau cercle', (tester) async {
    final repo = FakeCareRecipientRepository(careRecipients: [_simone, _marcel]);
    repo.circleMembers['proche-1'] = [
      const CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, fullName: 'Yann'),
    ];
    repo.circleMembers['proche-2'] = [
      const CircleMember(id: 'm3', profileId: 'p3', role: CircleMemberRole.principal, fullName: 'Alice'),
    ];
    await tester.pumpWidget(_page(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcel'));
    await tester.pumpAndSettle();

    expect(find.text('Le cercle de Marcel'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Yann'), findsNothing);
  });

  testWidgets('un membre dont le nom est illisible garde son rôle, avec un libellé neutre', (tester) async {
    final repo = FakeCareRecipientRepository();
    repo.circleMembers['proche-1'] = [
      const CircleMember(id: 'm2', profileId: 'profil-technique-42', role: CircleMemberRole.membre),
    ];
    await tester.pumpWidget(_section(makeListCircleMembers(repository: repo)));
    await tester.pumpAndSettle();

    expect(_roleOf(tester, 'Membre du cercle'), 'Membre');
    expect(find.textContaining('profil-technique-42'), findsNothing);
    expect(find.textContaining('m2'), findsNothing);
  });

  testWidgets('montre le pseudo quand le nom complet manque', (tester) async {
    final repo = FakeCareRecipientRepository();
    repo.circleMembers['proche-1'] = [
      const CircleMember(id: 'm2', profileId: 'p2', role: CircleMemberRole.membre, displayName: 'Bob'),
    ];
    await tester.pumpWidget(_section(makeListCircleMembers(repository: repo)));
    await tester.pumpAndSettle();

    expect(_roleOf(tester, 'Bob'), 'Membre');
    expect(find.text('Membre du cercle'), findsNothing);
  });

  testWidgets('un cercle sans membre lisible l\'explique', (tester) async {
    await tester.pumpWidget(_section(makeListCircleMembers(repository: FakeCareRecipientRepository())));
    await tester.pumpAndSettle();

    expect(find.text("Personne n'est encore inscrit dans ce cercle."), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('montre le chargement, puis l\'erreur en phrase, et réessaie', (tester) async {
    var answer = Completer<Result<List<CircleMember>>>();
    await tester.pumpWidget(_section(({required careRecipientId}) => answer.future));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.err(_membersError));
    await tester.pumpAndSettle();
    expect(find.text(_membersError.message), findsOneWidget);

    answer = Completer();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.ok([
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, fullName: 'Yann'),
    ]));
    await tester.pumpAndSettle();
    expect(_roleOf(tester, 'Yann'), 'Principal');
  });
}
