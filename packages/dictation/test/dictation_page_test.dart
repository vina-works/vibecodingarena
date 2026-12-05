import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/domain/entities/proposals.dart';
import 'package:vca_dictation/src/domain/repositories/audio_recorder.dart';
import 'package:vca_dictation/src/presentation/dictation_page.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeRecorder implements AudioRecorder {
  Result<void> startResult = const Result.ok(null);
  int starts = 0;
  int stops = 0;

  @override
  Future<Result<void>> start() async {
    starts++;
    return startResult;
  }

  @override
  Future<Result<String>> stop() async {
    stops++;
    return const Result.ok('/tmp/dictee.m4a');
  }
}

class _FakeDictate {
  final answers = <Completer<Result<Dictation>>>[];
  final calls = <(String, String)>[];

  Future<Result<Dictation>> call({required String careRecipientId, required String audioPath}) {
    calls.add((careRecipientId, audioPath));
    final answer = Completer<Result<Dictation>>();
    answers.add(answer);
    return answer.future;
  }
}

const _failure = AppError(AppErrorCode.unexpected, 'La dictée a échoué. Réessaie.');

Dictation _dictation(Proposals proposals) =>
    Dictation(text: 'Rendez-vous chez le dentiste et taxi', proposals: proposals);

Widget _app(_FakeRecorder recorder, _FakeDictate dictate) => MaterialApp(
      home: DictationPage(
          careRecipientId: 'proche-1', recorder: recorder, dictateAndExtract: dictate.call),
    );

Future<void> _record(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
  await tester.pump();
  await tester.tap(find.widgetWithText(FilledButton, 'Arrêter'));
  await tester.pump();
}

void main() {
  testWidgets('prêt, puis enregistrement en cours, puis traitement avec le bon proche',
      (tester) async {
    final recorder = _FakeRecorder();
    final dictate = _FakeDictate();
    await tester.pumpWidget(_app(recorder, dictate));
    expect(find.text('Ajout par dictée'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
    await tester.pump();
    expect(find.text('Enregistrement en cours'), findsOneWidget);
    expect(find.bySemanticsLabel('Arrêter'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Arrêter'));
    await tester.pump();
    expect(dictate.calls, [('proche-1', '/tmp/dictee.m4a')]);
    expect(find.text('Je cherche les tâches et les dépenses de ton message.'), findsOneWidget);
    // Pendant le traitement, aucun bouton ne relance une dictée.
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('affiche le texte transcrit, les tâches et les dépenses proposées', (tester) async {
    final dictate = _FakeDictate();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate));
    await _record(tester);
    dictate.answers.single.complete(Result.ok(_dictation(Proposals(
      tasks: [
        ProposedTask(
            title: 'Dentiste', type: ProposedTaskType.rdv, dueAt: DateTime(2026, 12, 9, 14, 30)),
        const ProposedTask(title: 'Pharmacie', type: ProposedTaskType.course),
      ],
      expenses: const [ProposedExpense(title: 'Taxi', amount: 23.5)],
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Rendez-vous chez le dentiste et taxi'), findsOneWidget);
    expect(find.text('Dentiste'), findsOneWidget);
    expect(find.text('Rendez-vous, le 9/12/2026 à 14h30'), findsOneWidget);
    expect(find.text('Course, sans échéance'), findsOneWidget);
    expect(find.text('Taxi'), findsOneWidget);
    expect(find.text('23,50 €'), findsOneWidget);
  });

  testWidgets('dit quand le message ne contient ni tâche ni dépense', (tester) async {
    final dictate = _FakeDictate();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate));
    await _record(tester);
    dictate.answers.single
        .complete(Result.ok(_dictation(const Proposals(tasks: [], expenses: []))));
    await tester.pumpAndSettle();
    expect(find.text("Je n'ai trouvé ni tâche ni dépense dans ton message."), findsOneWidget);
  });

  testWidgets("montre l'erreur en phrase, puis Réessayer revient à l'état prêt", (tester) async {
    final dictate = _FakeDictate();
    final recorder = _FakeRecorder();
    await tester.pumpWidget(_app(recorder, dictate));
    await _record(tester);
    dictate.answers.single.complete(const Result.err(_failure));
    await tester.pumpAndSettle();
    expect(find.text(_failure.message), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Réessayer'));
    await tester.pump();
    expect(find.text(_failure.message), findsNothing);
    await _record(tester);
    expect(dictate.calls, hasLength(2));
  });

  testWidgets("un micro indisponible s'affiche en erreur sans lancer la dictée", (tester) async {
    final dictate = _FakeDictate();
    final recorder = _FakeRecorder()..startResult = const Result.err(_failure);
    await tester.pumpWidget(_app(recorder, dictate));
    await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
    await tester.pumpAndSettle();
    expect(find.text(_failure.message), findsOneWidget);
    expect(dictate.calls, isEmpty);
  });

  testWidgets("quitter l'écran pendant l'enregistrement ferme le micro", (tester) async {
    final recorder = _FakeRecorder();
    await tester.pumpWidget(_app(recorder, _FakeDictate()));
    await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(recorder.stops, 1);
  });
}
