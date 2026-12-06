import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';

const _members = [
  Payer(profileId: 'moi', displayName: 'Moi'),
  Payer(profileId: 'profil-mia', displayName: 'Mia'),
  Payer(profileId: 'profil-leo', displayName: 'Léo'),
];

DoneTask _task(String id, TaskType type,
        {String? assignedTo,
        String? paidBy,
        double? amount,
        DateTime? dueAt,
        DateTime? endsAt,
        DateTime? doneAt}) =>
    DoneTask(
      type: type,
      assignedTo: assignedTo,
      paidBy: paidBy,
      amount: amount,
      dueAt: dueAt,
      endsAt: endsAt,
      doneAt: doneAt,
    );

EquityShare _share(EquityCounter counter, String profileId) =>
    counter.shares.singleWhere((s) => s.profileId == profileId);

void main() {
  test('compte les tâches faites par leur responsable, tous types confondus', () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('rdv', TaskType.rdv, assignedTo: 'moi'),
      _task('course', TaskType.course, assignedTo: 'moi'),
      _task('accompagnement', TaskType.accompagnement, assignedTo: 'profil-mia'),
      _task('depense', TaskType.depense, assignedTo: 'profil-mia', paidBy: 'moi', amount: 10),
    ]);

    expect(_share(counter, 'moi').doneTasks, 2);
    expect(_share(counter, 'profil-mia').doneTasks, 2);
  });

  test('ne compte pas une tâche faite sans responsable', () {
    final counter = EquityCounter.of(members: _members, tasks: [_task('d', TaskType.rdv)]);

    expect(counter.shares.map((s) => s.doneTasks), [0, 0, 0]);
  });

  test('somme les dépenses faites par payeur, au centime près', () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('taxi', TaskType.depense, paidBy: 'profil-mia', amount: 0.1),
      _task('pharmacie', TaskType.depense, paidBy: 'profil-mia', amount: 0.2),
      _task('loyer', TaskType.depense, paidBy: 'moi', amount: 1234.5),
    ]);

    expect(_share(counter, 'profil-mia').paidCents, 30);
    expect(_share(counter, 'profil-mia').paidAmount, 0.3);
    expect(_share(counter, 'moi').paidCents, 123450);
  });

  test("ignore une dépense sans montant, sans payeur, ou qui n'est pas une dépense", () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('b', TaskType.depense, paidBy: 'moi'),
      _task('c', TaskType.depense, amount: 50),
      _task('d', TaskType.course, paidBy: 'moi', amount: 50),
    ]);

    expect(_share(counter, 'moi').paidCents, 0);
  });

  test('montre à zéro un membre sans tâche ni dépense', () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('rdv', TaskType.rdv, assignedTo: 'moi'),
    ]);

    expect(_share(counter, 'profil-leo'),
        const EquityShare(profileId: 'profil-leo', displayName: 'Léo'));
    expect(counter.shares, hasLength(3));
  });

  test("n'invente pas de ligne pour une personne hors du cercle", () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('rdv', TaskType.rdv, assignedTo: 'ancien-membre'),
      _task('taxi', TaskType.depense, paidBy: 'ancien-membre', amount: 12),
    ]);

    expect(counter.shares.map((s) => s.profileId), isNot(contains('ancien-membre')));
  });

  test("garde l'ordre des membres du cercle : il donne la couleur de chacun", () {
    final counter = EquityCounter.of(members: const [
      Payer(profileId: 'p-1', displayName: 'Zoé'),
      Payer(profileId: 'p-2', displayName: 'Anne'),
    ], tasks: const []);

    expect(counter.shares.map((s) => s.profileId), ['p-1', 'p-2']);
  });

  test("compte le temps donné de l'échéance à la fin, par responsable", () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('rdv', TaskType.rdv,
          assignedTo: 'moi', dueAt: DateTime(2026, 12, 2, 14), endsAt: DateTime(2026, 12, 2, 15, 30)),
      _task('course', TaskType.course,
          assignedTo: 'moi', dueAt: DateTime(2026, 12, 3, 9), endsAt: DateTime(2026, 12, 3, 10)),
      _task('visite', TaskType.accompagnement,
          assignedTo: 'profil-mia', dueAt: DateTime(2026, 12, 4, 9), endsAt: DateTime(2026, 12, 4, 11)),
    ]);

    expect(_share(counter, 'moi').minutes, 150);
    expect(_share(counter, 'profil-mia').minutes, 120);
    expect(counter.withoutDuration, 0);
  });

  test("compte une tâche sans fin ou sans échéance, sans durée, et dit combien", () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('sans fin', TaskType.rdv, assignedTo: 'moi', dueAt: DateTime(2026, 12, 2, 14)),
      _task('sans date', TaskType.course, assignedTo: 'moi', endsAt: DateTime(2026, 12, 2, 15)),
      _task('loyer', TaskType.depense, assignedTo: 'moi', paidBy: 'moi', amount: 10),
      _task('ancien', TaskType.rdv, assignedTo: 'ancien-membre'),
    ]);

    expect(_share(counter, 'moi').doneTasks, 3);
    expect(_share(counter, 'moi').minutes, 0);
    // Une dépense n'a pas de durée à saisir ; un ancien membre ne compte pour personne.
    expect(counter.withoutDuration, 2);
  });

  test('range le temps et l\'argent par mois de réalisation', () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('rdv', TaskType.rdv,
          assignedTo: 'moi',
          dueAt: DateTime(2026, 7, 2, 14),
          endsAt: DateTime(2026, 7, 2, 16),
          doneAt: DateTime(2026, 7, 2, 17)),
      _task('loyer', TaskType.depense, paidBy: 'profil-mia', amount: 12.5, doneAt: DateTime(2026, 12, 1)),
      _task('sans date', TaskType.depense, paidBy: 'moi', amount: 3),
    ]);

    expect(counter.monthlyMinutes[6], 120);
    expect(counter.monthlyCents[11], 1250);
    expect(counter.monthlyMinutes.fold(0, (a, b) => a + b), 120);
    expect(counter.monthlyCents.fold(0, (a, b) => a + b), 1250);
  });
}
