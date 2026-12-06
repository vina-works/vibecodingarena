import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/elder_messages.dart';
import 'package:vca_aine/home_tabs.dart';
import 'package:vca_aine/speech.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_messages/vca_messages.dart';
import 'package:vca_shared/vca_shared.dart';

CircleMessage _message(String id, String author, String body, {bool mine = false}) => CircleMessage(
  id: id,
  careRecipientId: 'proche-1',
  authorId: mine ? 'aine-1' : 'auteur-$author',
  authorName: author,
  body: body,
  createdAt: DateTime.utc(2026, 12, 6, int.parse(id)),
  isMine: mine,
);

class _FakeThread {
  _FakeThread(this.messages);

  List<CircleMessage> messages;
  Result<List<CircleMessage>>? listFailure;
  AppError? sendFailure;
  int listCalls = 0;
  final sent = <(String, String)>[];

  Future<Result<List<CircleMessage>>> list({required String careRecipientId}) async {
    listCalls++;
    return listFailure ?? Result.ok(messages);
  }

  Future<Result<void>> send({required String careRecipientId, required String body}) async {
    sent.add((careRecipientId, body));
    final failure = sendFailure;
    if (failure != null) return Result.err(failure);
    messages = [...messages, _message('23', 'Robert', body, mine: true)];
    return const Result.ok(null);
  }
}

class _FakeSpeech implements SpeechSynthesizer {
  final spoken = <String>[];
  @override
  Future<Result<void>> speak(String text) async => Result.ok(spoken.add(text));
  @override
  Future<Result<void>> stop() async => const Result.ok(null);
}

Future<void> _pump(WidgetTester tester, _FakeThread thread, {_FakeSpeech? speech}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSimoneTheme(taille: SimoneTaille.senior),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ElderMessagesTab(
            careRecipientId: 'proche-1',
            messages: MessagesFeature(listMessages: thread.list, sendMessage: thread.send),
            speech: speech ?? _FakeSpeech(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _write(WidgetTester tester, String button, String text) async {
  await tester.tap(find.text(button));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.text('Envoyer'));
  await tester.pumpAndSettle();
}

void main() {
  final kate = _message('9', 'Kate', 'Papa, tu as aimé le jardin ?');
  final paul = _message('10', 'Paul', 'Je passe dimanche.');
  final mine = _message('11', 'Robert', 'Avec plaisir.', mine: true);

  testWidgets('met en avant le dernier message d\'un proche, à écouter', (tester) async {
    final speech = _FakeSpeech();
    await _pump(tester, _FakeThread([kate, paul, mine]), speech: speech);

    expect(find.text('Mes messages'), findsOneWidget);
    expect(find.text('Paul vous a écrit'), findsOneWidget);
    expect(find.text('« Je passe dimanche. »'), findsOneWidget);
    expect(find.textContaining('jardin'), findsNothing);
    final name = tester.widget<Text>(find.text('Paul'));
    expect(name.style?.decoration, TextDecoration.underline);

    await tester.tap(find.text('Écouter'));
    expect(speech.spoken, ['Paul vous a écrit : Je passe dimanche.']);
  });

  testWidgets('sans message, une phrase calme, et Robert peut quand même écrire', (tester) async {
    final thread = _FakeThread([]);
    await _pump(tester, thread);

    expect(find.text(noCircleMessagesMessage), findsOneWidget);
    expect(find.text('Écouter'), findsNothing);
    await _write(tester, 'Donner des nouvelles', 'Je vais bien.');

    expect(thread.sent, [('proche-1', 'Je vais bien.')]);
  });

  testWidgets('Répondre ouvre un grand champ ; Envoyer écrit au fil et relit', (tester) async {
    final thread = _FakeThread([kate]);
    await _pump(tester, thread);

    final reply = find.widgetWithText(FilledButton, 'Répondre');
    expect(tester.getSize(reply).height, greaterThanOrEqualTo(SimoneTaille.senior.cible));
    await _write(tester, 'Répondre', '  Oui, beaucoup.  ');

    expect(thread.sent, [('proche-1', 'Oui, beaucoup.')]);
    expect(thread.listCalls, 2);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Votre message est parti.'), findsOneWidget);
  });

  testWidgets('un message vide, trop long ou refusé ne part pas, dit à « vous »', (tester) async {
    final thread = _FakeThread([kate]);
    await _pump(tester, thread);

    Future<void> send(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.text('Envoyer'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Répondre'));
    await tester.pumpAndSettle();
    await send('   ');
    expect(find.text("Écrivez votre message avant de l'envoyer."), findsOneWidget);
    await send('a' * (circleMessageMaxLength + 1));
    expect(find.text('Votre message est trop long. Raccourcissez-le.'), findsOneWidget);
    expect(thread.sent, isEmpty);
    thread.sendFailure = const AppError(AppErrorCode.unexpected, "Ton message n'est pas parti.");
    await send('Oui.');
    expect(find.text("Votre message n'est pas parti. Réessayez."), findsOneWidget);
    expect(find.text('Oui.'), findsOneWidget);
  });

  testWidgets('une lecture qui échoue se dit à « vous » et se relance', (tester) async {
    final thread = _FakeThread([kate])
      ..listFailure = const Result.err(
        AppError(AppErrorCode.unexpected, 'Impossible de charger les messages. Réessaie.'),
      );
    await _pump(tester, thread);

    expect(find.text("Vos messages n'ont pas pu se charger. Réessayez."), findsOneWidget);

    thread.listFailure = null;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Kate vous a écrit'), findsOneWidget);
  });
}
