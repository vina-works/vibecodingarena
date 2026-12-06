import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:vca_circle/src/domain/entities/invitation_link.dart';
import 'package:vca_circle/src/domain/usecases/create_circle_invitation.dart';
import 'package:vca_circle/src/presentation/invite_member_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_circle_invitation_repository.dart';

final _base = Uri.parse('https://vca.tenkko.fr');
final _link = invitationLink(_base, 'jeton').toString();
final _email = find.widgetWithText(TextField, 'Adresse e-mail de la personne à inviter');
const _create = 'Créer le lien';

Future<FakeCircleInvitationRepository> _page(WidgetTester tester) async {
  final repo = FakeCircleInvitationRepository();
  await tester.pumpWidget(MaterialApp(
    home: InviteMemberPage(
      careRecipientId: 'proche-1',
      careRecipientName: 'Simone',
      createCircleInvitation: makeCreateCircleInvitation(repository: repo),
      linkBase: _base,
    ),
  ));
  return repo;
}

Future<void> _submit(WidgetTester tester, String email) async {
  await tester.enterText(_email, email);
  await tester.tap(find.text(_create));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("une adresse invalide donne un message, sans rien demander à la base", (tester) async {
    final repo = await _page(tester);
    await _submit(tester, 'lea@');

    expect(find.text("Cette adresse e-mail n'est pas valide."), findsOneWidget);
    expect(repo.createCalls, 0);
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets("montre le lien, un QR code du même lien, et sa date d'expiration", (tester) async {
    final repo = await _page(tester);
    await _submit(tester, 'Lea@Exemple.fr');

    expect(repo.lastEmail, 'lea@exemple.fr');
    expect(find.text(_link), findsOneWidget);
    expect(find.text('Ce lien sert une seule fois et expire le 13/12/2026.'), findsOneWidget);

    // QrImageView garde son texte privé : on compare son dessin à celui d'un QR code du lien attendu.
    final shown = await tester.runAsync(() => captureImage(tester.element(find.byType(QrImageView))));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: RepaintBoundary(child: QrImageView(data: _link, size: 200, backgroundColor: Colors.white)))),
    ));
    final expected = await tester.runAsync(() => captureImage(tester.element(find.byType(QrImageView))));
    await expectLater(shown, matchesReferenceImage(expected!));
  });

  testWidgets('« Copier le lien » met le lien dans le presse-papiers', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    await _page(tester);
    await _submit(tester, 'lea@exemple.fr');

    await tester.tap(find.text('Copier le lien'));
    await tester.pumpAndSettle();

    expect(copied, _link);
    expect(find.text('Lien copié.'), findsOneWidget);
  });

  testWidgets("trop d'invitations : le refus s'affiche en phrase et l'adresse reste", (tester) async {
    final repo = await _page(tester);
    repo.error = const AppError(AppErrorCode.conflict, "Trop d'invitations en attente. Réessaie plus tard.");
    await _submit(tester, 'lea@exemple.fr');

    expect(find.text("Trop d'invitations en attente. Réessaie plus tard."), findsOneWidget);
    expect(tester.widget<TextField>(_email).controller!.text, 'lea@exemple.fr');
    expect(find.byType(QrImageView), findsNothing);
  });
}
