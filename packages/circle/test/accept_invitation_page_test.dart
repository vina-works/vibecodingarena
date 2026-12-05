import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/invitation_preview.dart';
import 'package:vca_circle/src/domain/usecases/accept_circle_invitation.dart';
import 'package:vca_circle/src/domain/usecases/preview_circle_invitation.dart';
import 'package:vca_circle/src/presentation/accept_invitation_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_invitation_acceptance_repository.dart';

final _token = 'a' * 43;
const _join = 'Rejoindre le cercle';
const _title = "Paul t'invite à rejoindre le cercle de Rose";
const _valid = InvitationPreview(status: InvitationStatus.valid, careRecipientName: 'Rose', inviterName: 'Paul');

/// Les messages d'un lien qui ne permet pas de rejoindre le cercle.
const _messages = {
  InvitationStatus.expired: 'Ce lien a expiré. Demande un nouveau lien à la personne qui t\'a invité.',
  InvitationStatus.used: 'Ce lien a déjà servi.',
  InvitationStatus.revoked: 'Cette invitation a été annulée.',
  InvitationStatus.unknown: "Ce lien d'invitation n'est pas valide.",
  InvitationStatus.alreadyMember: 'Tu fais déjà partie de ce cercle.',
};

/// L'écran, ouvert sur [repo]. [accept] remplace l'acceptation du faux repository.
Future<List<String>> _page(WidgetTester tester, FakeInvitationAcceptanceRepository repo,
    {AcceptCircleInvitation? accept}) async {
  final done = <String>[];
  await tester.pumpWidget(MaterialApp(
    home: AcceptInvitationPage(
      token: _token,
      previewCircleInvitation: makePreviewCircleInvitation(repository: repo),
      acceptCircleInvitation: accept ?? makeAcceptCircleInvitation(repository: repo),
      onDone: done.add,
    ),
  ));
  await tester.pumpAndSettle();
  return done;
}

FilledButton _button(WidgetTester tester) => tester.widget<FilledButton>(find.widgetWithText(FilledButton, _join));

void main() {
  testWidgets('un lien valable dit qui invite et chez qui, puis fait rejoindre le cercle', (tester) async {
    final repo = FakeInvitationAcceptanceRepository()
      ..preview = _valid
      ..outcome = const AcceptInvitationOutcome(status: InvitationStatus.joined, careRecipientId: 'proche-1');
    final done = await _page(tester, repo);
    expect(find.text(_title), findsOneWidget);
    expect((repo.calls, repo.lastToken), (1, _token));

    await tester.tap(find.text(_join));
    await tester.pumpAndSettle();

    expect(repo.calls, 2);
    expect(find.text('Tu fais maintenant partie du cercle de Rose'), findsOneWidget);
    expect(done, ['proche-1']);
  });

  for (final MapEntry(key: status, value: message) in _messages.entries) {
    testWidgets("l'aperçu $status affiche « $message », sans bouton", (tester) async {
      await _page(tester, FakeInvitationAcceptanceRepository()..preview = InvitationPreview(status: status));
      expect(find.text(message), findsOneWidget);
      expect(find.text(_join), findsNothing);
    });

    testWidgets('un lien devenu $status pendant la lecture affiche « $message »', (tester) async {
      final repo = FakeInvitationAcceptanceRepository()
        ..preview = _valid
        ..outcome = AcceptInvitationOutcome(status: status);
      final done = await _page(tester, repo);
      await tester.tap(find.text(_join));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.text(_join), findsNothing);
      expect(done, isEmpty);
    });
  }

  testWidgets("le bouton est désactivé pendant l'appel : un double appui n'envoie qu'une demande", (tester) async {
    final answer = Completer<Result<AcceptInvitationOutcome>>();
    var calls = 0;
    final done = await _page(tester, FakeInvitationAcceptanceRepository()..preview = _valid,
        accept: ({required token}) {
      calls++;
      return answer.future;
    });

    await tester.tap(find.text(_join));
    await tester.pump();
    await tester.tap(find.text(_join));
    await tester.pump();
    expect(calls, 1);
    expect(_button(tester).onPressed, isNull);

    answer.complete(const Result.ok(AcceptInvitationOutcome(status: InvitationStatus.joined, careRecipientId: 'p')));
    await tester.pumpAndSettle();
    expect(done, ['p']);
  });

  testWidgets("une erreur à l'envoi s'affiche en phrase et laisse réessayer", (tester) async {
    final repo = FakeInvitationAcceptanceRepository()..preview = _valid;
    await _page(tester, repo);
    const failure = AppError(AppErrorCode.unexpected, "Tu n'as pas pu rejoindre le cercle. Réessaie.");
    repo.error = failure;

    await tester.tap(find.text(_join));
    await tester.pumpAndSettle();

    expect(find.text(failure.message), findsOneWidget);
    expect(_button(tester).onPressed, isNotNull);
  });

  testWidgets("un aperçu qui ne se charge pas s'affiche en phrase, puis réessaie", (tester) async {
    const failure = AppError(AppErrorCode.unexpected, "L'invitation n'a pas pu se charger. Réessaie.");
    final repo = FakeInvitationAcceptanceRepository()..error = failure;
    await _page(tester, repo);
    expect(find.text(failure.message), findsOneWidget);

    repo
      ..error = null
      ..preview = _valid;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
  });

  testWidgets("sans le nom de la personne qui invite, l'écran reste lisible", (tester) async {
    await _page(tester, FakeInvitationAcceptanceRepository()
      ..preview = const InvitationPreview(status: InvitationStatus.valid, careRecipientName: 'Rose'));
    expect(find.text("Un proche t'invite à rejoindre le cercle de Rose"), findsOneWidget);
  });

  testWidgets("sans aucun nom, le titre ne montre jamais « null »", (tester) async {
    await _page(tester, FakeInvitationAcceptanceRepository()
      ..preview = const InvitationPreview(status: InvitationStatus.valid));
    expect(find.text("Un proche t'invite à rejoindre le cercle de ton proche"), findsOneWidget);
  });
}
