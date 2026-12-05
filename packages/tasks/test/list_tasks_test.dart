import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';

import 'fake_task_repository.dart';

Task _task(String id, DateTime? dueAt) => Task(
      id: id,
      careRecipientId: 'proche-1',
      title: 'Tâche $id',
      type: TaskType.rdv,
      dueAt: dueAt,
    );

List<String> _ids(Result<List<Task>> r) =>
    r.when(ok: (tasks) => [for (final t in tasks) t.id], err: (e) => fail('erreur inattendue : $e'));

void main() {
  test('trie par échéance croissante, les tâches sans échéance à la fin', () async {
    final repo = FakeTaskRepository(Result.ok([
      _task('sans-date', null),
      _task('dans-un-mois', DateTime.utc(2027, 1, 10)),
      _task('demain', DateTime.utc(2026, 12, 6, 9)),
      _task('demain-tot', DateTime.utc(2026, 12, 6, 8)),
    ]));

    final res = await makeListTasks(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), ['demain-tot', 'demain', 'dans-un-mois', 'sans-date']);
    expect(repo.lastCareRecipientId, 'proche-1');
  });

  test('garde l\'ordre reçu entre deux tâches de même échéance', () async {
    final same = DateTime.utc(2026, 12, 6, 9);
    final repo = FakeTaskRepository(Result.ok([
      _task('b', same),
      _task('a', same),
      _task('z', null),
      _task('y', null),
    ]));

    final res = await makeListTasks(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), ['b', 'a', 'z', 'y']);
  });

  test('retourne une liste vide quand la personne aidée n\'a aucune tâche', () async {
    final repo = FakeTaskRepository(const Result.ok([]));

    final res = await makeListTasks(repository: repo)(careRecipientId: 'proche-1');

    expect(_ids(res), isEmpty);
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(AppErrorCode.unexpected, 'Une erreur est survenue, réessaie.');
    final repo = FakeTaskRepository(const Result.err(error));

    final res = await makeListTasks(repository: repo)(careRecipientId: 'proche-1');

    expect(res.when(ok: (_) => null, err: (e) => e), same(error));
  });

  test('refuse une personne aidée vide sans appeler le repository', () async {
    final repo = FakeTaskRepository(const Result.ok([]));

    final res = await makeListTasks(repository: repo)(careRecipientId: '  ');

    expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.validation);
    expect(repo.calls, 0);
  });
}
