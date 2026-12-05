import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/complete_task.dart';
import 'package:vca_tasks/src/domain/usecases/take_task.dart';

import 'fake_task_repository.dart';

Task _task({TaskStatus status = TaskStatus.aFaire, String? assignedTo, String note = ''}) => Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Cardiologue',
      type: TaskType.rdv,
      dueAt: null,
      status: status,
      assignedTo: assignedTo,
      note: note,
    );

Object? _outcome(Result<Task> res) => res.when(ok: (t) => t, err: (e) => e);

void main() {
  late FakeTaskRepository repo;
  Future<Object?> take(Task task, {String? me = 'moi'}) async {
    repo = FakeTaskRepository(Result.ok([task]));
    return _outcome(await makeTakeTask(repository: repo, currentUserId: () => me)(task));
  }

  Future<Object?> complete(Task task, String note) async {
    repo = FakeTaskRepository(Result.ok([task]));
    return _outcome(await makeCompleteTask(repository: repo)(task, note: note));
  }

  test("« Je m'en occupe » me désigne responsable et passe la tâche en pris_en_charge", () async {
    final task = await take(_task()) as Task;
    expect([task.assignedTo, task.status], ['moi', TaskStatus.prisEnCharge]);
  });

  test("« Je m'en occupe » refuse sans appeler la base : déjà prise, déjà faite, pas connecté", () async {
    for (final (outcome, expected) in [
      (await take(_task(assignedTo: 'profil-2')), alreadyTakenError),
      (await take(_task(status: TaskStatus.fait)), alreadyDoneError),
      (await take(_task(), me: null), notSignedInError),
    ]) {
      expect(outcome, expected);
    }
  });

  test('« Fait » passe la tâche en fait et enregistre la note, sans espaces autour', () async {
    final task = await complete(_task(status: TaskStatus.prisEnCharge), '  Tout va bien.  ') as Task;
    expect([task.status, task.note, repo.lastNote], [TaskStatus.fait, 'Tout va bien.', 'Tout va bien.']);
  });

  test('« Fait » avec une note vide garde la note déjà posée', () async {
    final task = await complete(_task(note: 'Prendre la carte vitale.'), '   ') as Task;
    expect([task.note, repo.lastNote], ['Prendre la carte vitale.', null]);
  });

  test('« Fait » refuse une tâche déjà faite, sans appeler la base', () async {
    expect(await complete(_task(status: TaskStatus.fait), 'Encore'), alreadyDoneError);
    expect(repo.updates, 0);
  });
}
