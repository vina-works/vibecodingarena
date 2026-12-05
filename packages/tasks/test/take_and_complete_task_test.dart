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

FakeTaskRepository _repo(Task task) => FakeTaskRepository(Result.ok([task]));

AppError? _error<T>(Result<T> res) => res.when(ok: (_) => null, err: (e) => e);

Task? _value(Result<Task> res) => res.when(ok: (t) => t, err: (_) => null);

void main() {
  group('makeTakeTask', () {
    test("me désigne responsable et passe la tâche en pris_en_charge", () async {
      final task = _task();
      final repo = _repo(task);
      final res = await makeTakeTask(repository: repo, currentUserId: () => 'moi')(task);

      final updated = _value(res)!;
      expect(updated.assignedTo, 'moi');
      expect(updated.status, TaskStatus.prisEnCharge);
      expect(repo.lastAssigneeId, 'moi');
    });

    test('refuse une tâche qui a déjà un responsable, sans appeler la base', () async {
      final task = _task(assignedTo: 'profil-2');
      final repo = _repo(task);
      final res = await makeTakeTask(repository: repo, currentUserId: () => 'moi')(task);

      expect(_error(res), alreadyTakenError);
      expect(repo.updates, 0);
    });

    test('refuse une tâche déjà faite', () async {
      final task = _task(status: TaskStatus.fait);
      final repo = _repo(task);
      final res = await makeTakeTask(repository: repo, currentUserId: () => 'moi')(task);

      expect(_error(res), alreadyDoneError);
      expect(repo.updates, 0);
    });

    test('refuse sans profil connecté', () async {
      final task = _task();
      final repo = _repo(task);
      final res = await makeTakeTask(repository: repo, currentUserId: () => null)(task);

      expect(_error(res)?.code, AppErrorCode.unauthenticated);
      expect(repo.updates, 0);
    });

    test("rend l'erreur du repository", () async {
      final task = _task();
      final repo = _repo(task)
        ..updateError = const AppError(AppErrorCode.conflict, "Quelqu'un vient de la prendre.");
      final res = await makeTakeTask(repository: repo, currentUserId: () => 'moi')(task);

      expect(_error(res)?.message, "Quelqu'un vient de la prendre.");
    });
  });

  group('makeCompleteTask', () {
    test('passe la tâche en fait et enregistre la note saisie, sans espaces autour', () async {
      final task = _task(status: TaskStatus.prisEnCharge, assignedTo: 'moi');
      final repo = _repo(task);
      final res = await makeCompleteTask(repository: repo)(task, note: '  Tout va bien.  ');

      final updated = _value(res)!;
      expect(updated.status, TaskStatus.fait);
      expect(updated.note, 'Tout va bien.');
      expect(repo.lastNote, 'Tout va bien.');
    });

    test("une note vide ne remplace pas la note déjà posée", () async {
      final task = _task(note: 'Prendre la carte vitale.');
      final repo = _repo(task);
      final res = await makeCompleteTask(repository: repo)(task, note: '   ');

      expect(repo.lastNote, isNull);
      expect(_value(res)!.note, 'Prendre la carte vitale.');
    });

    test('refuse une tâche déjà faite, sans appeler la base', () async {
      final task = _task(status: TaskStatus.fait);
      final repo = _repo(task);
      final res = await makeCompleteTask(repository: repo)(task, note: 'Encore');

      expect(_error(res), alreadyDoneError);
      expect(repo.updates, 0);
    });

    test("rend l'erreur du repository", () async {
      final task = _task();
      final repo = _repo(task)
        ..updateError = const AppError(AppErrorCode.forbidden, "Tu n'as pas le droit.");
      final res = await makeCompleteTask(repository: repo)(task);

      expect(_error(res)?.code, AppErrorCode.forbidden);
    });
  });
}
