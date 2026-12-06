import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/domain/entities/proposals.dart';
import 'package:vca_dictation/src/domain/repositories/task_adder.dart';
import 'package:vca_dictation/src/domain/usecases/add_proposals.dart';
import 'package:vca_shared/vca_shared.dart';

typedef _Added = ({
  String careRecipientId,
  String title,
  ProposedTaskType type,
  DateTime? dueAt,
  String note,
  double? amount,
});

class _FakeAdder implements TaskAdder {
  final added = <_Added>[];

  /// Titres dont l'ajout échoue.
  final failing = <String>{};

  @override
  Future<Result<void>> addTask({
    required String careRecipientId,
    required String title,
    required ProposedTaskType type,
    DateTime? dueAt,
    String note = '',
    double? amount,
  }) async {
    if (failing.contains(title)) return const Result.err(_failure);
    added.add((
      careRecipientId: careRecipientId,
      title: title,
      type: type,
      dueAt: dueAt,
      note: note,
      amount: amount,
    ));
    return const Result.ok(null);
  }
}

const _failure = AppError(
  AppErrorCode.unexpected,
  "La tâche n'a pas pu être ajoutée.",
);

final _dentist = ProposedTask(
  title: ' Dentiste ',
  type: ProposedTaskType.rdv,
  dueAt: DateTime(2026, 12, 9, 14, 30),
  note: ' Carte vitale ',
);
const _pharmacy = ProposedTask(
  title: 'Pharmacie',
  type: ProposedTaskType.course,
);
final _taxi = ProposedExpense(
  title: 'Taxi',
  amount: 23.5,
  date: DateTime(2026, 12, 8),
);

void main() {
  test(
    'crée une tâche par proposition, la dépense en type depense avec son montant',
    () async {
      final adder = _FakeAdder();
      final add = makeAddProposals(adder: adder);

      final result = await add(
        careRecipientId: 'proche-1',
        proposals: Proposals(tasks: [_dentist, _pharmacy], expenses: [_taxi]),
      );

      final outcome = (result as Ok<ProposalsAdding>).value;
      expect(outcome.addedCount, 3);
      expect(outcome.error, isNull);
      expect(outcome.remaining.tasks, isEmpty);
      expect(outcome.remaining.expenses, isEmpty);
      expect(adder.added, [
        (
          careRecipientId: 'proche-1',
          title: 'Dentiste',
          type: ProposedTaskType.rdv,
          dueAt: DateTime(2026, 12, 9, 14, 30),
          note: 'Carte vitale',
          amount: null,
        ),
        (
          careRecipientId: 'proche-1',
          title: 'Pharmacie',
          type: ProposedTaskType.course,
          dueAt: null,
          note: '',
          amount: null,
        ),
        (
          careRecipientId: 'proche-1',
          title: 'Taxi',
          type: ProposedTaskType.depense,
          dueAt: DateTime(2026, 12, 8),
          note: '',
          amount: 23.5,
        ),
      ]);
    },
  );

  group('refuse sans rien enregistrer', () {
    Future<void> expectRefused(
      Proposals proposals,
      AppError error, {
      String careRecipientId = 'proche-1',
    }) async {
      final adder = _FakeAdder();
      final result = await makeAddProposals(adder: adder)(
        careRecipientId: careRecipientId,
        proposals: proposals,
      );
      expect((result as Err).error, error);
      expect(adder.added, isEmpty);
    }

    test('sans personne aidée', () async {
      await expectRefused(
        const Proposals(tasks: [_pharmacy], expenses: []),
        noCareRecipientToAddError,
        careRecipientId: ' ',
      );
    });

    test('quand toutes les propositions sont retirées', () async {
      await expectRefused(
        const Proposals(tasks: [], expenses: []),
        nothingToAddError,
      );
    });

    test("un titre de tâche vide, même si d'autres sont valides", () async {
      await expectRefused(
        const Proposals(
          tasks: [
            _pharmacy,
            ProposedTask(title: '  ', type: ProposedTaskType.course),
          ],
          expenses: [],
        ),
        emptyProposalTitleError,
      );
    });

    test('un titre de dépense vide', () async {
      await expectRefused(
        const Proposals(
          tasks: [_pharmacy],
          expenses: [ProposedExpense(title: '', amount: 5)],
        ),
        emptyProposalTitleError,
      );
    });

    test('un titre trop long', () async {
      await expectRefused(
        Proposals(
          tasks: [
            ProposedTask(
              title: 'a' * (maxProposalTitleLength + 1),
              type: ProposedTaskType.course,
            ),
          ],
          expenses: const [],
        ),
        proposalTitleTooLongError,
      );
    });

    test("une tâche passée en dépense sans montant", () async {
      await expectRefused(
        const Proposals(
          tasks: [
            ProposedTask(title: 'Coiffeur', type: ProposedTaskType.depense),
          ],
          expenses: [],
        ),
        missingExpenseAmountError,
      );
    });

    for (final (label, amount) in [
      ('vide', null),
      ('nul', 0.0),
      ('négatif', -3.0),
    ]) {
      test('un montant $label', () async {
        await expectRefused(
          Proposals(
            tasks: const [_pharmacy],
            expenses: [ProposedExpense(title: 'Taxi', amount: amount)],
          ),
          missingExpenseAmountError,
        );
      });
    }
  });

  test(
    "une tâche passée en dépense garde son montant, les autres types l'ignorent",
    () async {
      final adder = _FakeAdder();
      await makeAddProposals(adder: adder)(
        careRecipientId: 'proche-1',
        proposals: const Proposals(
          tasks: [
            ProposedTask(
              title: 'Coiffeur',
              type: ProposedTaskType.depense,
              amount: 18,
            ),
            ProposedTask(
              title: 'Pain',
              type: ProposedTaskType.course,
              amount: 2,
            ),
          ],
          expenses: [],
        ),
      );

      expect(adder.added.map((a) => (a.title, a.type, a.amount)), [
        ('Coiffeur', ProposedTaskType.depense, 18.0),
        ('Pain', ProposedTaskType.course, null),
      ]);
    },
  );

  test('un échec partiel dit lesquelles restent à enregistrer', () async {
    final adder = _FakeAdder()..failing.addAll({'Pharmacie', 'Taxi'});
    final add = makeAddProposals(adder: adder);

    final result = await add(
      careRecipientId: 'proche-1',
      proposals: Proposals(tasks: [_dentist, _pharmacy], expenses: [_taxi]),
    );

    final outcome = (result as Ok<ProposalsAdding>).value;
    expect(outcome.addedCount, 1);
    expect(outcome.error, _failure);
    expect(outcome.remaining.tasks, [same(_pharmacy)]);
    expect(outcome.remaining.expenses, [same(_taxi)]);
    expect(adder.added.map((a) => a.title), ['Dentiste']);
  });

  group('parseProposedAmount', () {
    test('lit un montant à la française', () {
      expect((parseProposedAmount('12,50') as Ok).value, 12.5);
      expect((parseProposedAmount('1 234,5 €') as Ok).value, 1234.5);
      expect((parseProposedAmount('8') as Ok).value, 8.0);
    });

    test('un champ vide donne null', () {
      expect((parseProposedAmount('  ') as Ok).value, isNull);
    });

    test('refuse ce qui ne se lit pas comme un nombre', () {
      expect(
        (parseProposedAmount('douze') as Err).error,
        invalidExpenseAmountError,
      );
      expect(
        (parseProposedAmount('1,2,3') as Err).error,
        invalidExpenseAmountError,
      );
    });
  });
}
