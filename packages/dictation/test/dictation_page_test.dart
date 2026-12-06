import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/domain/entities/proposals.dart';
import 'package:vca_dictation/src/domain/repositories/audio_recorder.dart';
import 'package:vca_dictation/src/domain/repositories/transcriber.dart';
import 'package:vca_dictation/src/domain/usecases/add_proposals.dart';
import 'package:vca_dictation/src/presentation/dictation_page.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeRecorder implements AudioRecorder {
  Result<void> startResult = const Result.ok(null);
  int starts = 0;
  int stops = 0;
  final _audioController = StreamController<Uint8List>.broadcast();

  @override
  Stream<Uint8List> get audio => _audioController.stream;

  @override
  Future<Result<void>> start() async {
    starts++;
    return startResult;
  }

  @override
  Future<void> stop() async {
    stops++;
    await _audioController.close();
  }
}

class _FakeDictate {
  final answers = <Completer<Result<Dictation>>>[];
  final calls = <(String, Stream<Uint8List>)>[];
  void Function(String partial)? onPartial;
  DictationCancellation? cancellation;

  Future<Result<Dictation>> call({
    required String careRecipientId,
    required Stream<Uint8List> audio,
    void Function(String partial)? onPartial,
    DictationCancellation? cancellation,
  }) {
    calls.add((careRecipientId, audio));
    this.onPartial = onPartial;
    this.cancellation = cancellation;
    final answer = Completer<Result<Dictation>>();
    answers.add(answer);
    return answer.future;
  }
}

/// Faux ajout : garde les propositions reçues, et répond ce qu'on lui dit.
class _FakeAdd {
  final calls = <Proposals>[];
  Completer<Result<ProposalsAdding>>? answer;

  /// Sans [answer], tout est enregistré.
  Future<Result<ProposalsAdding>> call({
    required String careRecipientId,
    required Proposals proposals,
  }) {
    calls.add(proposals);
    final pending = answer;
    if (pending != null) return pending.future;
    return Future.value(
      Result.ok(
        ProposalsAdding(
          addedCount: proposals.tasks.length + proposals.expenses.length,
          remaining: const Proposals(tasks: [], expenses: []),
        ),
      ),
    );
  }
}

const _failure = AppError(
  AppErrorCode.unexpected,
  'La dictée a échoué. Réessaie.',
);

Dictation _dictation(Proposals proposals) => Dictation(
  text: 'Rendez-vous chez le dentiste et taxi',
  proposals: proposals,
);

Widget _app(_FakeRecorder recorder, _FakeDictate dictate, [_FakeAdd? add]) =>
    MaterialApp(
      home: DictationPage(
        careRecipientId: 'proche-1',
        recorder: recorder,
        dictateAndExtract: dictate.call,
        addProposals: (add ?? _FakeAdd()).call,
      ),
    );

final _proposals = Proposals(
  tasks: [
    ProposedTask(
      title: 'Dentiste',
      type: ProposedTaskType.rdv,
      dueAt: DateTime(2026, 12, 9, 14, 30),
    ),
    const ProposedTask(
      title: 'Pharmacie',
      type: ProposedTaskType.course,
      note: 'Ordonnance',
    ),
  ],
  expenses: [
    ProposedExpense(title: 'Taxi', amount: 23.5, date: DateTime(2026, 12, 8)),
  ],
);

/// Dicte un message dont l'extraction donne [proposals].
Future<void> _dictate(
  WidgetTester tester,
  _FakeDictate dictate,
  Proposals proposals,
) async {
  await _record(tester);
  dictate.answers.single.complete(Result.ok(_dictation(proposals)));
  await tester.pumpAndSettle();
}

Finder _field(String label, {int at = 0}) =>
    find.widgetWithText(TextField, label).at(at);

Future<void> _tapText(WidgetTester tester, String text, {int at = 0}) async {
  final target = find.text(text).at(at);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _tapTooltip(WidgetTester tester, String tooltip) async {
  final target = find.byTooltip(tooltip);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  final button = find.widgetWithText(FilledButton, 'Enregistrer');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _record(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
  await tester.pump();
  await tester.tap(find.widgetWithText(FilledButton, 'Arrêter'));
  await tester.pump();
}

void main() {
  testWidgets(
    'prêt, puis enregistrement en cours, puis traitement avec le bon proche',
    (tester) async {
      final recorder = _FakeRecorder();
      final dictate = _FakeDictate();
      await tester.pumpWidget(_app(recorder, dictate));
      expect(find.text('Ajout par dictée'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
      await tester.pump();
      expect(find.text('Enregistrement en cours'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Enregistrement en cours'),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        ),
        findsOneWidget,
      );
      expect(find.text("Je t'écoute…"), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text("Je t'écoute…"),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        ),
        findsNothing,
      );
      expect(find.bySemanticsLabel('Arrêter'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Arrêter'));
      await tester.pump();
      expect(dictate.calls.single.$1, 'proche-1');
      expect(
        find.text('Je cherche les tâches et les dépenses de ton message.'),
        findsOneWidget,
      );
      // Pendant le traitement, aucun bouton ne relance une dictée.
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    },
  );

  testWidgets("affiche le texte au fur et à mesure de l'enregistrement", (
    tester,
  ) async {
    final recorder = _FakeRecorder();
    final dictate = _FakeDictate();
    await tester.pumpWidget(_app(recorder, dictate));
    await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
    await tester.pump();
    expect(find.text("Je t'écoute…"), findsOneWidget);

    dictate.onPartial?.call('Rendez-vous dentiste');
    await tester.pump();
    expect(find.text('Rendez-vous dentiste'), findsOneWidget);
    expect(find.text("Je t'écoute…"), findsNothing);
  });

  testWidgets(
    'affiche le texte transcrit et chaque proposition dans des champs modifiables',
    (tester) async {
      final dictate = _FakeDictate();
      final add = _FakeAdd();
      await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
      await _dictate(tester, dictate, _proposals);
      expect(find.text('Rendez-vous chez le dentiste et taxi'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Dentiste'), findsOneWidget);
      expect(find.text('Rendez-vous'), findsOneWidget);
      expect(find.text('Le 9/12/2026 à 14h30'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Ordonnance'), findsOneWidget);
      expect(find.text('Sans échéance'), findsWidgets);
      expect(find.widgetWithText(TextField, 'Taxi'), findsOneWidget);
      expect(find.widgetWithText(TextField, '23,5'), findsOneWidget);
      expect(find.text('Le 8/12/2026'), findsOneWidget);
      // Rien n'est enregistré sans l'appui sur « Enregistrer ».
      expect(add.calls, isEmpty);
    },
  );

  testWidgets(
    "l'aidant corrige titre, type, échéance et note d'une tâche, et la dépense",
    (tester) async {
      final dictate = _FakeDictate();
      final add = _FakeAdd();
      await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
      await _dictate(tester, dictate, _proposals);

      await tester.enterText(
        find.widgetWithText(TextField, 'Dentiste'),
        'Dentiste Dr Martin',
      );
      await _tapText(tester, 'Rendez-vous');
      await _tapText(tester, 'Accompagnement');
      await tester.enterText(_field('Note'), 'Prendre la carte vitale');
      await _tapText(tester, 'Sans échéance', at: 0);
      await tester.enterText(
        find.widgetWithText(TextField, 'Taxi'),
        'Taxi retour',
      );
      await tester.enterText(find.widgetWithText(TextField, '23,5'), '30,20');
      await _tapText(tester, 'Sans date');
      await _save(tester);

      final saved = add.calls.single;
      final dentist = saved.tasks[0];
      expect(dentist.title, 'Dentiste Dr Martin');
      expect(dentist.type, ProposedTaskType.accompagnement);
      expect(dentist.note, 'Prendre la carte vitale');
      // « Sans échéance » de la première tâche efface son échéance.
      expect(dentist.dueAt, isNull);
      expect(saved.tasks[1].title, 'Pharmacie');
      expect(saved.tasks[1].note, 'Ordonnance');
      final taxi = saved.expenses.single;
      expect(taxi.title, 'Taxi retour');
      expect(taxi.amount, 30.2);
      expect(taxi.date, isNull);
    },
  );

  testWidgets('passer une tâche en dépense demande son montant', (
    tester,
  ) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(tester, dictate, _proposals);
    expect(find.widgetWithText(TextField, 'Montant en euros'), findsOneWidget);

    await _tapText(tester, 'Course');
    await _tapText(tester, 'Dépense');
    expect(
      find.widgetWithText(TextField, 'Montant en euros'),
      findsNWidgets(2),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Montant en euros').first,
      '7,90',
    );
    await _save(tester);

    final pharmacy = add.calls.single.tasks[1];
    expect(pharmacy.type, ProposedTaskType.depense);
    expect(pharmacy.amount, 7.9);
  });

  testWidgets("l'échéance choisie dans le calendrier part avec la tâche", (
    tester,
  ) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(tester, dictate, _proposals);

    await _tapText(tester, "Changer l'échéance");
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Le 15/12/2026 à 14h30'), findsOneWidget);
    await _save(tester);

    expect(add.calls.single.tasks.first.dueAt, DateTime(2026, 12, 15, 14, 30));
  });

  testWidgets("une proposition retirée n'est pas envoyée à l'enregistrement", (
    tester,
  ) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(tester, dictate, _proposals);

    await tester.tap(find.byTooltip('Retirer cette tâche').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Retirer cette dépense'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Dentiste'), findsNothing);
    await _save(tester);

    final saved = add.calls.single;
    expect(saved.tasks.map((t) => t.title), ['Pharmacie']);
    expect(saved.expenses, isEmpty);
    expect(
      find.text('1 proposition enregistrée dans le planning.'),
      findsOneWidget,
    );
  });

  testWidgets('tout retirer cache le bouton Enregistrer', (tester) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(
      tester,
      dictate,
      const Proposals(
        tasks: [ProposedTask(title: 'Pain', type: ProposedTaskType.course)],
        expenses: [],
      ),
    );

    await tester.tap(find.byTooltip('Retirer cette tâche'));
    await tester.pumpAndSettle();

    expect(find.text('Tu as retiré toutes les propositions.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Enregistrer'), findsNothing);
    expect(add.calls, isEmpty);
  });

  testWidgets('enregistrer annonce le nombre de propositions ajoutées', (
    tester,
  ) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(tester, dictate, _proposals);

    await _save(tester);

    expect(add.calls, hasLength(1));
    expect(
      find.text('3 propositions enregistrées dans le planning.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Enregistrer'), findsNothing);
  });

  testWidgets(
    "le bouton est désactivé pendant l'envoi : un double appui n'enregistre qu'une fois",
    (tester) async {
      final dictate = _FakeDictate();
      final add = _FakeAdd()..answer = Completer();
      await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
      await _dictate(tester, dictate, _proposals);

      final button = find.widgetWithText(FilledButton, 'Enregistrer');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.tap(button, warnIfMissed: false);
      await tester.pump();
      expect(add.calls, hasLength(1));
    },
  );

  testWidgets("un montant illisible s'affiche en phrase sans rien envoyer", (
    tester,
  ) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(tester, dictate, _proposals);

    await tester.enterText(find.widgetWithText(TextField, '23,5'), 'vingt');
    await _save(tester);

    expect(find.text(invalidExpenseAmountError.message), findsOneWidget);
    expect(add.calls, isEmpty);
    // Les champs gardent ce que l'aidant a saisi.
    expect(find.widgetWithText(TextField, 'vingt'), findsOneWidget);
  });

  testWidgets(
    "le refus de l'enregistrement s'affiche en phrase et garde les propositions",
    (tester) async {
      final dictate = _FakeDictate();
      final add = _FakeAdd()
        ..answer = (Completer()
          ..complete(const Result.err(missingExpenseAmountError)));
      await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
      await _dictate(tester, dictate, _proposals);

      await tester.enterText(find.widgetWithText(TextField, '23,5'), '');
      await _save(tester);

      expect(add.calls.single.expenses.single.amount, isNull);
      expect(find.text(missingExpenseAmountError.message), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Dentiste'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Enregistrer'), findsOneWidget);
    },
  );

  testWidgets('un échec partiel garde et nomme les propositions qui restent', (
    tester,
  ) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd()..answer = Completer();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(tester, dictate, _proposals);

    await _save(tester);
    final sent = add.calls.single;
    add.answer!.complete(
      Result.ok(
        ProposalsAdding(
          addedCount: 1,
          remaining: Proposals(tasks: [sent.tasks[1]], expenses: sent.expenses),
          error: _failure,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        '1 proposition enregistrée. Restent à enregistrer : Pharmacie, Taxi. '
        '${_failure.message}',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Dentiste'), findsNothing);
    expect(find.widgetWithText(TextField, 'Pharmacie'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Taxi'), findsOneWidget);

    // Un nouvel essai n'envoie que ce qui reste.
    add.answer = null;
    await _save(tester);
    expect(add.calls.last.tasks.map((t) => t.title), ['Pharmacie']);
    expect(add.calls.last.expenses.map((e) => e.title), ['Taxi']);
    expect(
      find.text('2 propositions enregistrées dans le planning.'),
      findsOneWidget,
    );
  });

  testWidgets(
    "après un échec partiel, retirer une proposition efface le message d'échec",
    (tester) async {
      final dictate = _FakeDictate();
      final add = _FakeAdd()..answer = Completer();
      await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
      await _dictate(tester, dictate, _proposals);

      await _save(tester);
      final sent = add.calls.single;
      add.answer!.complete(
        Result.ok(
          ProposalsAdding(
            addedCount: 1,
            remaining: Proposals(
              tasks: [sent.tasks[1]],
              expenses: sent.expenses,
            ),
            error: _failure,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Restent à enregistrer'), findsOneWidget);

      await _tapTooltip(tester, 'Retirer cette tâche');
      expect(find.textContaining('Restent à enregistrer'), findsNothing);
      expect(find.widgetWithText(TextField, 'Taxi'), findsOneWidget);

      await _tapTooltip(tester, 'Retirer cette dépense');
      expect(
        find.text('Tu as retiré toutes les propositions.'),
        findsOneWidget,
      );
      expect(find.textContaining('Restent à enregistrer'), findsNothing);
      expect(add.calls, hasLength(1));
    },
  );

  testWidgets("retirer une dépense efface aussi le message d'échec", (
    tester,
  ) async {
    final dictate = _FakeDictate();
    final add = _FakeAdd()
      ..answer = (Completer()
        ..complete(const Result.err(missingExpenseAmountError)));
    await tester.pumpWidget(_app(_FakeRecorder(), dictate, add));
    await _dictate(tester, dictate, _proposals);

    await _save(tester);
    expect(find.text(missingExpenseAmountError.message), findsOneWidget);

    await _tapTooltip(tester, 'Retirer cette dépense');
    expect(find.text(missingExpenseAmountError.message), findsNothing);
  });

  testWidgets('dit quand le message ne contient ni tâche ni dépense', (
    tester,
  ) async {
    final dictate = _FakeDictate();
    await tester.pumpWidget(_app(_FakeRecorder(), dictate));
    await _record(tester);
    dictate.answers.single.complete(
      Result.ok(_dictation(const Proposals(tasks: [], expenses: []))),
    );
    await tester.pumpAndSettle();
    expect(
      find.text("Je n'ai trouvé ni tâche ni dépense dans ton message."),
      findsOneWidget,
    );
  });

  testWidgets(
    "montre l'erreur en phrase, puis Réessayer revient à l'état prêt",
    (tester) async {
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
    },
  );

  testWidgets(
    "un micro indisponible s'affiche en erreur sans lancer la dictée",
    (tester) async {
      final dictate = _FakeDictate();
      final recorder = _FakeRecorder()
        ..startResult = const Result.err(_failure);
      await tester.pumpWidget(_app(recorder, dictate));
      await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
      await tester.pumpAndSettle();
      expect(find.text(_failure.message), findsOneWidget);
      expect(dictate.calls, isEmpty);
    },
  );

  testWidgets("quitter l'écran pendant l'enregistrement ferme le micro", (
    tester,
  ) async {
    final recorder = _FakeRecorder();
    await tester.pumpWidget(_app(recorder, _FakeDictate()));
    await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(recorder.stops, 1);
  });
}
