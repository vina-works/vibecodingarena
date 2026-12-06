import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_messages/vca_messages.dart';
import 'package:vca_shared/vca_shared.dart';

final _now = DateTime(2026, 12, 6, 11);

CircleMessage _message(String id, String author, String body, DateTime at, {bool mine = false}) =>
    CircleMessage(
      id: id,
      careRecipientId: 'cr-1',
      authorId: author,
      authorName: author,
      body: body,
      createdAt: at,
      isMine: mine,
    );

/// Faux use cases : un fil en mémoire, et une trace des envois.
class _Fake {
  _Fake(this.messages);

  List<CircleMessage> messages;
  Result<List<CircleMessage>>? listError;
  Result<void> sendResult = const Result.ok(null);
  final sent = <String>[];

  Future<Result<List<CircleMessage>>> list({required String careRecipientId}) async =>
      listError ?? Result.ok(messages);

  // caregiversOnly accepté : le faux suit SendCircleMessage avant et après #409.
  Future<Result<void>> send({
    required String careRecipientId,
    required String body,
    bool caregiversOnly = false,
  }) async {
    sent.add(body);
    if (sendResult.isOk) {
      messages = [...messages, _message('new', 'Antoine', body, _now, mine: true)];
    }
    return sendResult;
  }
}

Future<void> _pump(WidgetTester tester, _Fake fake) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: CircleMessagesPage(
          careRecipientId: 'cr-1',
          listMessages: fake.list,
          sendMessage: fake.send,
          now: () => _now,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('montre chaque message avec son auteur, son heure et son jour', (tester) async {
    await _pump(
      tester,
      _Fake([
        _message('m1', 'Maxime', 'Il a planté les tulipes.', DateTime(2026, 12, 3, 16, 20)),
        _message('m2', 'Kate', 'Papa, tu as aimé le jardin ?', DateTime(2026, 12, 6, 10, 2)),
        _message(
          'm3',
          'Antoine',
          'Je prends les courses.',
          DateTime(2026, 12, 6, 10, 41),
          mine: true,
        ),
      ]),
    );

    expect(find.text('Jeudi 3 décembre'), findsOneWidget);
    expect(find.text("Aujourd'hui"), findsOneWidget);
    expect(find.text('Maxime'), findsOneWidget);
    expect(find.text('16 h 20'), findsOneWidget);
    expect(find.text('Papa, tu as aimé le jardin ?'), findsOneWidget);
    expect(find.text('Moi'), findsOneWidget);
    expect(find.text('Antoine'), findsNothing);
  });

  testWidgets('un fil vide invite à écrire le premier message', (tester) async {
    await _pump(tester, _Fake([]));

    expect(find.text('Aucun message pour l\'instant. Écris le premier au cercle.'), findsOneWidget);
  });

  testWidgets('une lecture en erreur se relance avec Réessayer', (tester) async {
    final fake = _Fake([_message('m1', 'Kate', 'Bonjour', DateTime(2026, 12, 6, 9))])
      ..listError = const Result.err(AppError(AppErrorCode.unexpected, 'Impossible de charger.'));
    await _pump(tester, fake);
    expect(find.text('Impossible de charger.'), findsOneWidget);

    fake.listError = null;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Bonjour'), findsOneWidget);
  });

  testWidgets('Envoyer écrit au cercle, vide le champ et montre le message', (tester) async {
    final fake = _Fake([]);
    await _pump(tester, fake);
    final send = find.widgetWithText(FilledButton, 'Envoyer');
    expect(tester.widget<FilledButton>(send).onPressed, isNull, reason: 'rien à envoyer');

    await tester.enterText(find.byType(TextField), 'Je prends les courses mardi.');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(fake.sent, ['Je prends les courses mardi.']);
    expect(find.text('Je prends les courses mardi.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  testWidgets('un envoi refusé garde le texte et dit pourquoi', (tester) async {
    final fake = _Fake([])
      ..sendResult = const Result.err(AppError(AppErrorCode.forbidden, 'Tu ne peux pas écrire.'));
    await _pump(tester, fake);

    await tester.enterText(find.byType(TextField), 'Bonjour');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Envoyer'));
    await tester.pumpAndSettle();

    expect(find.text('Tu ne peux pas écrire.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Bonjour');
  });

  testWidgets("la fin d’un envoi ne vide pas le brouillon d’un autre cercle", (tester) async {
    final oldSend = Completer<Result<void>>();
    final asked = <String>[];
    Widget page(String id) => MaterialApp(
      home: Scaffold(
        body: CircleMessagesPage(
          careRecipientId: id,
          listMessages: ({required careRecipientId}) async {
            asked.add(careRecipientId);
            return const Result.ok([]);
          },
          sendMessage: ({required careRecipientId, required body, caregiversOnly = false}) => oldSend.future,
        ),
      ),
    );
    final field = find.byType(TextField);
    final send = find.widgetWithText(FilledButton, 'Envoyer');
    await tester.pumpWidget(page('cr-1'));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Premier cercle');
    await tester.pump();
    await tester.tap(send);
    await tester.pump();

    await tester.pumpWidget(page('cr-2'));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Nouveau brouillon');
    await tester.pump();
    oldSend.complete(const Result.ok(null));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(field).controller!.text, 'Nouveau brouillon');
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
    expect(asked, ['cr-1', 'cr-2']);
  });

  testWidgets('changer de proche relit le fil du nouveau proche', (tester) async {
    final asked = <String>[];
    Widget page(String id) => MaterialApp(
      home: Scaffold(
        body: CircleMessagesPage(
          careRecipientId: id,
          listMessages: ({required careRecipientId}) async {
            asked.add(careRecipientId);
            return Result.ok([
              _message('m-$careRecipientId', 'Kate', 'Fil de $careRecipientId', _now),
            ]);
          },
          sendMessage: ({required careRecipientId, required body, caregiversOnly = false}) async =>
              const Result.ok(null),
          now: () => _now,
        ),
      ),
    );
    await tester.pumpWidget(page('cr-1'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pour le cercle de cr-1');
    await tester.pumpWidget(page('cr-2'));
    await tester.pumpAndSettle();

    expect(asked, ['cr-1', 'cr-2']);
    expect(find.text('Fil de cr-2'), findsOneWidget);
    expect(find.text('Fil de cr-1'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
      reason: 'un brouillon écrit pour un proche ne part pas au cercle d\'un autre',
    );
  });
}
