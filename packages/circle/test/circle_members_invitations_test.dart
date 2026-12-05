import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/circle_invitation.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_pending_invitations.dart';
import 'package:vca_circle/src/domain/usecases/revoke_circle_invitation.dart';
import 'package:vca_circle/src/presentation/circle_members_section.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';
import 'fake_circle_invitation_repository.dart';

final _now = DateTime.utc(2026, 12, 6, 12);
const _cancel = "Annuler l'invitation";

/// Le cercle de Simone : p1 est son principal, p2 un simple membre, et lea@exemple.fr est invitée.
Future<FakeCircleInvitationRepository> _section(WidgetTester tester,
    {required String currentProfileId, List<CircleMember>? members}) async {
  final people = FakeCareRecipientRepository()
    ..circleMembers['proche-1'] = members ??
        [
          CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _now, displayName: 'Yann'),
          CircleMember(id: 'm2', profileId: 'p2', role: CircleMemberRole.membre, joinedAt: _now, displayName: 'Bruno'),
        ];
  final invitations = FakeCircleInvitationRepository()
    ..invitations.add(CircleInvitation(
      id: 'inv-1',
      careRecipientId: 'proche-1',
      email: 'lea@exemple.fr',
      invitedBy: 'p1',
      createdAt: _now,
      expiresAt: _now.add(const Duration(days: 7)),
    ));
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: ListView(children: [
        CircleMembersSection(
          careRecipientId: 'proche-1',
          careRecipientName: 'Simone',
          listCircleMembers: makeListCircleMembers(repository: people),
          currentProfileId: currentProfileId,
          listPendingInvitations: makeListPendingInvitations(repository: invitations, now: () => _now),
          revokeCircleInvitation: makeRevokeCircleInvitation(repository: invitations),
        ),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
  return invitations;
}

/// Le texte de fin de ligne (le rôle ou « Invité ») de la ligne qui porte [title].
String _statusOf(WidgetTester tester, String title) =>
    (tester.widget<ListTile>(find.widgetWithText(ListTile, title)).trailing! as Text).data!;

void main() {
  testWidgets("une invitation en attente apparaît avec son adresse et « Invité »", (tester) async {
    await _section(tester, currentProfileId: 'p1');

    expect(_statusOf(tester, 'lea@exemple.fr'), 'Invité');
    expect(_statusOf(tester, 'Yann'), 'Principal');
    expect(find.text(_cancel), findsOneWidget);
  });

  testWidgets("une ligne du cercle sans date d'entrée apparaît « Invité », pas avec son rôle", (tester) async {
    await _section(tester, currentProfileId: 'p1', members: [
      CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _now, displayName: 'Yann'),
      const CircleMember(id: 'm3', profileId: 'p3', role: CircleMemberRole.membre, joinedAt: null, displayName: 'Paul'),
    ]);

    expect(_statusOf(tester, 'Paul'), 'Invité');
  });

  testWidgets("annuler l'invitation la retire de la liste et le confirme", (tester) async {
    final invitations = await _section(tester, currentProfileId: 'p1');

    await tester.tap(find.text(_cancel));
    await tester.pumpAndSettle();

    expect(invitations.lastRevokedId, 'inv-1');
    expect(find.text('lea@exemple.fr'), findsNothing);
    expect(find.text('Invitation annulée.'), findsOneWidget);
  });

  testWidgets("le bouton reste désactivé pendant l'annulation : un double appui n'envoie qu'une demande",
      (tester) async {
    final answer = Completer<Result<void>>();
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          CircleMembersSection(
            careRecipientId: 'proche-1',
            careRecipientName: 'Simone',
            listCircleMembers: ({required careRecipientId}) async => Result.ok([
              CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _now, displayName: 'Yann'),
            ]),
            currentProfileId: 'p1',
            listPendingInvitations: ({required careRecipientId}) async => Result.ok([
              CircleInvitation(id: 'inv-1', careRecipientId: 'proche-1', email: 'lea@exemple.fr', invitedBy: 'p1',
                  createdAt: _now, expiresAt: _now.add(const Duration(days: 7))),
            ]),
            revokeCircleInvitation: ({required invitationId}) {
              calls++;
              return answer.future;
            },
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_cancel));
    await tester.pump();
    await tester.tap(find.text(_cancel));
    await tester.pump();
    expect(calls, 1);
    expect(find.bySemanticsLabel("Annuler l'invitation de lea@exemple.fr"), findsOneWidget);

    answer.complete(const Result.ok(null));
    await tester.pumpAndSettle();
    expect(find.text('lea@exemple.fr'), findsNothing);
  });

  testWidgets("une annulation refusée s'affiche en phrase et garde la ligne", (tester) async {
    final invitations = await _section(tester, currentProfileId: 'p1');
    const refused = AppError(AppErrorCode.conflict, 'Cette invitation a déjà été acceptée.');
    invitations.error = refused;

    await tester.tap(find.text(_cancel));
    await tester.pumpAndSettle();

    expect(invitations.lastRevokedId, 'inv-1');
    expect(find.text(refused.message), findsOneWidget);
    expect(_statusOf(tester, 'lea@exemple.fr'), 'Invité');
  });

  testWidgets("les invitations qui ne se chargent pas le disent en phrase, sans cacher les membres", (tester) async {
    const failure = AppError(AppErrorCode.unexpected, "Les invitations n'ont pas pu se charger. Réessaie.");
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          CircleMembersSection(
            careRecipientId: 'proche-1',
            careRecipientName: 'Simone',
            listCircleMembers: ({required careRecipientId}) async => Result.ok([
              CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: _now, displayName: 'Yann'),
            ]),
            currentProfileId: 'p1',
            listPendingInvitations: ({required careRecipientId}) async => const Result.err(failure),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text(failure.message), findsOneWidget);
    expect(_statusOf(tester, 'Yann'), 'Principal');
  });

  testWidgets("un simple membre voit l'invitation, mais pas le bouton pour l'annuler", (tester) async {
    await _section(tester, currentProfileId: 'p2');

    expect(_statusOf(tester, 'lea@exemple.fr'), 'Invité');
    expect(find.text(_cancel), findsNothing);
  });

  testWidgets("un principal encore invité ne voit pas le bouton pour annuler", (tester) async {
    await _section(tester, currentProfileId: 'p1', members: [
      const CircleMember(id: 'm1', profileId: 'p1', role: CircleMemberRole.principal, joinedAt: null, displayName: 'Yann'),
    ]);

    expect(_statusOf(tester, 'lea@exemple.fr'), 'Invité');
    expect(find.text(_cancel), findsNothing);
  });
}
