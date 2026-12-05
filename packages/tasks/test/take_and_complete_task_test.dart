import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/complete_task.dart';
import 'package:vca_tasks/src/domain/usecases/take_task.dart';

import 'fake_task_repository.dart';

Object? _outcome(Result<Task> res) => res.when(ok: (t) => t, err: (e) => e);

void main() {
  late FakeTaskRepository repo;
  Future<Object?> take(Task task, {String? me = 'moi'}) async {
    repo = FakeTaskRepository(Result.ok([task]));
    return _outcome(await makeTakeTask(repository: repo, currentUserId: () => me)(task));
  }

  Future<Object?> complete(Task task, String note, {String? paidBy, String? me = 'moi'}) async {
    repo = FakeTaskRepository(Result.ok([task]));
    final completeTask = makeCompleteTask(repository: repo, currentUserId: () => me);
    return _outcome(await completeTask(task, note: note, paidBy: paidBy));
  }

  const pharmacie = Task(
    id: 't-2',
    careRecipientId: 'proche-1',
    title: 'Pharmacie',
    type: TaskType.depense,
    dueAt: null,
    amount: 12.5,
  );

  test('« Fait » sur une dépense pose le profil connecté comme payeur par défaut', () async {
    final task = await complete(pharmacie, '') as Task;
    expect([task.status, task.paidBy, repo.lastPaidBy], [TaskStatus.fait, 'moi', 'moi']);
  });

  test('« Fait » sur une dépense enregistre le payeur choisi', () async {
    final task = await complete(pharmacie, '', paidBy: 'profil-mia') as Task;
    expect([task.paidBy, repo.lastPaidBy], ['profil-mia', 'profil-mia']);
  });

  test('« Fait » sur une dépense sans payeur choisi refuse sans session, sans appeler la base',
      () async {
    expect(await complete(pharmacie, '', me: null), notSignedInError);
    expect(repo.updates, 0);
  });

  test("« Fait » sur une tâche qui n'est pas une dépense ne pose aucun payeur", () async {
    final task = await complete(cardiologue(), '', paidBy: 'profil-mia') as Task;
    expect([task.status, task.paidBy, repo.lastPaidBy], [TaskStatus.fait, null, null]);
  });

  test("« Fait » sur une tâche qui n'est pas une dépense n'a pas besoin de session", () async {
    final task = await complete(cardiologue(), '', me: null) as Task;
    expect(task.status, TaskStatus.fait);
  });

  test("« Je m'en occupe » me désigne responsable et passe la tâche en pris_en_charge", () async {
    final task = await take(cardiologue()) as Task;
    expect([task.assignedTo, task.status], ['moi', TaskStatus.prisEnCharge]);
  });

  test("« Je m'en occupe » refuse sans appeler la base : déjà prise, déjà faite, pas connecté", () async {
    for (final (outcome, expected) in [
      (await take(cardiologue(assignedTo: 'profil-2')), alreadyTakenError),
      (await take(cardiologue(status: TaskStatus.fait)), alreadyDoneError),
      (await take(cardiologue(), me: null), notSignedInError),
    ]) {
      expect(outcome, expected);
    }
  });

  test('« Fait » passe la tâche en fait et enregistre la note, sans espaces autour', () async {
    final task = await complete(cardiologue(status: TaskStatus.prisEnCharge), '  Tout va bien.  ') as Task;
    expect([task.status, task.note, repo.lastNote], [TaskStatus.fait, 'Tout va bien.', 'Tout va bien.']);
  });

  test('« Fait » avec une note vide garde la note déjà posée', () async {
    final task = await complete(cardiologue(note: 'Prendre la carte vitale.'), '   ') as Task;
    expect([task.note, repo.lastNote], ['Prendre la carte vitale.', null]);
  });

  test('« Fait » refuse une tâche déjà faite, sans appeler la base', () async {
    expect(await complete(cardiologue(status: TaskStatus.fait), 'Encore'), alreadyDoneError);
    expect(repo.updates, 0);
  });
}
