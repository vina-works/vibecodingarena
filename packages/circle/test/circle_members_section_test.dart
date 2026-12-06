import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/entities/circle_invitation.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_circle/src/domain/usecases/list_pending_invitations.dart';
import 'package:vca_circle/src/presentation/circle_members_section.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';
import 'fake_circle_invitation_repository.dart';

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

final _joined = DateTime.utc(2026, 11);

void main() {
  testWidgets('choisir un proche montre les membres de son cercle, nom et rôle, le principal en premier',
      (tester) async {
    final repo = FakeCareRecipientRepository(careRecipients: [_simone, _marcel]);
    repo.circleMembers['proche-1'] = [
      CircleMember(id: 'm2', profileId: 'p2', role: CircleMemberRole.membre, joinedAt: _joined, displayName: 'Bruno'),
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Yann'),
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
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Yann'),
    ];
    repo.circleMembers['proche-2'] = [
      CircleMember(id: 'm3', profileId: 'p3', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Alice'),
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

  testWidgets('montre le pseudo à défaut du nom, sinon un libellé neutre, jamais un identifiant', (tester) async {
    final repo = FakeCareRecipientRepository();
    repo.circleMembers['proche-1'] = [
      CircleMember(id: 'm2', profileId: 'profil-technique-42', role: CircleMemberRole.membre, joinedAt: _joined),
      CircleMember(id: 'm3', profileId: 'p3', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Bob'),
    ];
    await tester.pumpWidget(_section(makeListCircleMembers(repository: repo)));
    await tester.pumpAndSettle();

    expect(_roleOf(tester, 'Bob'), 'Principal');
    expect(_roleOf(tester, 'Membre du cercle'), 'Membre');
    expect(find.textContaining('profil-technique-42'), findsNothing);
  });

  testWidgets('un cercle sans membre lisible l\'explique', (tester) async {
    await tester.pumpWidget(_section(makeListCircleMembers(repository: FakeCareRecipientRepository())));
    await tester.pumpAndSettle();

    expect(find.text("Ce cercle n'a encore aucun membre."), findsOneWidget);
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

    answer.complete(Result.ok([
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Yann'),
    ]));
    await tester.pumpAndSettle();
    expect(_roleOf(tester, 'Yann'), 'Principal');
  });

  testWidgets('annuler une invitation déjà acceptée affiche le message, retire la ligne et montre le nouveau membre',
      (tester) async {
    final people = FakeCareRecipientRepository();
    people.circleMembers['proche-1'] = [
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Yann'),
    ];
    final invitations = FakeCircleInvitationRepository()
      ..invitations.add(CircleInvitation(
        id: 'inv-1',
        careRecipientId: 'proche-1',
        email: 'lea@exemple.fr',
        invitedBy: 'p1',
        createdAt: _joined,
        expiresAt: _joined.add(const Duration(days: 7)),
      ));

    Future<Result<void>> revoke({required String invitationId}) async {
      invitations.invitations.clear();
      people.circleMembers['proche-1'] = [
        ...people.circleMembers['proche-1']!,
        CircleMember(id: 'm2', profileId: 'p2', role: CircleMemberRole.membre, joinedAt: _joined, displayName: 'Léa'),
      ];
      return const Result.err(AppError(AppErrorCode.conflict, 'Cette invitation a déjà été acceptée.'));
    }

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          CircleMembersSection(
            careRecipientId: 'proche-1',
            careRecipientName: 'Simone',
            currentProfileId: 'p1',
            listCircleMembers: makeListCircleMembers(repository: people),
            listPendingInvitations: makeListPendingInvitations(repository: invitations, now: () => _joined),
            revokeCircleInvitation: revoke,
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('lea@exemple.fr'), findsOneWidget);
    expect(people.listMembersCalls, 1);
    expect(invitations.listCalls, 1);

    await tester.tap(find.text("Annuler l'invitation"));
    await tester.pumpAndSettle();

    expect(find.text('Cette invitation a déjà été acceptée.'), findsOneWidget);
    expect(find.text('lea@exemple.fr'), findsNothing);
    expect(find.text('Léa'), findsOneWidget);
    expect(_roleOf(tester, 'Léa'), 'Membre');
    expect(invitations.listCalls, 2);
    expect(people.listMembersCalls, 2);
  });

  testWidgets('annuler une invitation introuvable affiche le message et retire la ligne', (tester) async {
    final people = FakeCareRecipientRepository();
    people.circleMembers['proche-1'] = [
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _joined, displayName: 'Yann'),
    ];
    final invitations = FakeCircleInvitationRepository()
      ..invitations.add(CircleInvitation(
        id: 'inv-1',
        careRecipientId: 'proche-1',
        email: 'lea@exemple.fr',
        invitedBy: 'p1',
        createdAt: _joined,
        expiresAt: _joined.add(const Duration(days: 7)),
      ));

    Future<Result<void>> revoke({required String invitationId}) async {
      invitations.invitations.clear();
      return const Result.err(AppError(AppErrorCode.notFound, "Cette invitation n'existe plus."));
    }

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          CircleMembersSection(
            careRecipientId: 'proche-1',
            careRecipientName: 'Simone',
            currentProfileId: 'p1',
            listCircleMembers: makeListCircleMembers(repository: people),
            listPendingInvitations: makeListPendingInvitations(repository: invitations, now: () => _joined),
            revokeCircleInvitation: revoke,
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('lea@exemple.fr'), findsOneWidget);
    expect(people.listMembersCalls, 1);
    expect(invitations.listCalls, 1);

    await tester.tap(find.text("Annuler l'invitation"));
    await tester.pumpAndSettle();

    expect(find.text("Cette invitation n'existe plus."), findsOneWidget);
    expect(find.text('lea@exemple.fr'), findsNothing);
    expect(invitations.listCalls, 2);
    expect(people.listMembersCalls, 2);
  });
}
