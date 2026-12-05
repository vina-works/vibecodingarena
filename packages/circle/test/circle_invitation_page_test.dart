import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/accept_circle_invitation.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/invite_to_circle.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';
import 'fake_circle_invitation_repository.dart';

final _email = find.widgetWithText(TextField, 'Adresse e-mail du proche à inviter');
final _invite = find.widgetWithText(FilledButton, 'Envoyer l\'invitation');

Future<List<String?>> _pump(WidgetTester tester, FakeCircleInvitationRepository invitations,
    {FakeCareRecipientRepository? repo, String? invitationToken}) async {
  final selected = <String?>[];
  repo ??= FakeCareRecipientRepository(careRecipients: [const CareRecipient(id: 'proche-1', fullName: 'Simone')]);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: CirclePage(
        onCareRecipientSelected: selected.add,
        listMyCareRecipients: makeListMyCareRecipients(repository: repo),
        createCareRecipient: makeCreateCareRecipient(repository: repo),
        listCircleMembers: makeListCircleMembers(repository: repo),
        inviteToCircle: makeInviteToCircle(repository: invitations),
        acceptCircleInvitation: makeAcceptCircleInvitation(repository: invitations),
        invitationToken: invitationToken,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return selected;
}

void main() {
  testWidgets('le formulaire d\'invitation apparaît pour le proche choisi et envoie l\'adresse', (tester) async {
    final invitations = FakeCircleInvitationRepository();
    await _pump(tester, invitations);
    expect(_email, findsNothing);

    await tester.tap(find.text('Simone'));
    await tester.pumpAndSettle();
    await tester.enterText(_email, 'lea@exemple.fr');
    await tester.ensureVisible(_invite);
    await tester.tap(_invite);
    await tester.pumpAndSettle();

    expect(invitations.invited, [('proche-1', 'lea@exemple.fr')]);
    expect(find.text('Invitation envoyée à lea@exemple.fr.'), findsOneWidget);
    expect(tester.widget<TextField>(_email).controller!.text, isEmpty);
  });

  testWidgets("une erreur d'envoi s'affiche et garde l'adresse", (tester) async {
    final invitations = FakeCircleInvitationRepository()
      ..inviteError = const AppError(AppErrorCode.conflict, 'Cette personne fait déjà partie du cercle.');
    await _pump(tester, invitations);
    await tester.tap(find.text('Simone'));
    await tester.pumpAndSettle();
    await tester.enterText(_email, 'lea@exemple.fr');
    await tester.ensureVisible(_invite);
    await tester.tap(_invite);
    await tester.pumpAndSettle();

    expect(find.text('Cette personne fait déjà partie du cercle.'), findsOneWidget);
    expect(tester.widget<TextField>(_email).controller!.text, 'lea@exemple.fr');
  });

  testWidgets("arrivé par le lien, l'invité accepte : le proche est choisi et la liste rechargée", (tester) async {
    final invitations = FakeCircleInvitationRepository();
    final repo = FakeCareRecipientRepository(careRecipients: [const CareRecipient(id: 'proche-1', fullName: 'Simone')]);
    final selected = await _pump(tester, invitations, repo: repo, invitationToken: 'jeton-1');

    expect(invitations.accepted, ['jeton-1']);
    expect(selected, ['proche-1']);
    expect(find.text('Tu as rejoint le cercle.'), findsOneWidget);
  });

  testWidgets("un lien refusé dit pourquoi", (tester) async {
    final invitations = FakeCircleInvitationRepository()
      ..acceptError = const AppError(AppErrorCode.notFound, 'Cette invitation a déjà servi ou a été remplacée.');
    final selected = await _pump(tester, invitations, invitationToken: 'jeton-1');

    expect(selected, isEmpty);
    expect(find.text('Cette invitation a déjà servi ou a été remplacée.'), findsOneWidget);
  });
}
