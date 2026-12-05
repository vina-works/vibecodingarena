import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';

const _members = [
  Payer(profileId: 'moi', displayName: 'Moi'),
  Payer(profileId: 'profil-mia', displayName: 'Mia'),
  Payer(profileId: 'profil-leo', displayName: 'Léo'),
];

Task _task(String id, TaskType type,
        {TaskStatus status = TaskStatus.fait, String? assignedTo, String? paidBy, double? amount}) =>
    Task(
      id: id,
      careRecipientId: 'proche-1',
      title: id,
      type: type,
      dueAt: null,
      status: status,
      assignedTo: assignedTo,
      paidBy: paidBy,
      amount: amount,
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

  test("ne compte pas une tâche qui n'est pas faite, ni une tâche faite sans responsable", () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('a', TaskType.rdv, status: TaskStatus.aFaire, assignedTo: 'moi'),
      _task('b', TaskType.rdv, status: TaskStatus.enAttente, assignedTo: 'moi'),
      _task('c', TaskType.rdv, status: TaskStatus.prisEnCharge, assignedTo: 'moi'),
      _task('d', TaskType.rdv),
    ]);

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

  test("ignore une dépense pas encore faite, sans montant, sans payeur, ou qui n'est pas une dépense",
      () {
    final counter = EquityCounter.of(members: _members, tasks: [
      _task('a', TaskType.depense, status: TaskStatus.prisEnCharge, paidBy: 'moi', amount: 50),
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

  test('range les membres par pseudo, ceux dont le pseudo est caché à la fin', () {
    final counter = EquityCounter.of(members: const [
      Payer(profileId: 'p-1'),
      Payer(profileId: 'p-2', displayName: 'mia'),
      Payer(profileId: 'p-3', displayName: 'Léo'),
      Payer(profileId: 'p-4', displayName: 'Anne'),
    ], tasks: const []);

    expect(counter.shares.map((s) => s.profileId), ['p-4', 'p-3', 'p-2', 'p-1']);
  });
}
