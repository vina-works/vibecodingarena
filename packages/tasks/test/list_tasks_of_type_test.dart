import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks_of_type.dart';

import 'fake_task_repository.dart';

Task _task(String id, TaskType type, DateTime? dueAt, {double? amount}) => Task(
      id: id,
      careRecipientId: 'proche-1',
      title: 'Tâche $id',
      type: type,
      dueAt: dueAt,
      status: TaskStatus.enAttente,
      amount: amount,
    );

void main() {
  test('ne garde que les dépenses, dans l\'ordre des échéances, avec montant et statut', () async {
    final repo = FakeTaskRepository(Result.ok([
      _task('pharmacie', TaskType.depense, null),
      _task('cardiologue', TaskType.rdv, DateTime.utc(2026, 12, 6)),
      _task('loyer', TaskType.depense, DateTime.utc(2026, 12, 31), amount: 450),
      _task('taxi', TaskType.depense, DateTime.utc(2026, 12, 7), amount: 23.5),
      _task('courses', TaskType.course, null),
    ]));

    final res = await makeListTasksOfType(repository: repo)(
      careRecipientId: 'proche-1',
      type: TaskType.depense,
    );

    final tasks = res.when(ok: (t) => t, err: (e) => fail('erreur inattendue : $e'));
    expect([for (final t in tasks) t.id], ['taxi', 'loyer', 'pharmacie']);
    expect([for (final t in tasks) t.amount], [23.5, 450, null]);
    expect(tasks.every((t) => t.status == TaskStatus.enAttente), isTrue);
    expect(repo.lastCareRecipientId, 'proche-1');
  });

  test('retourne une liste vide quand aucune tâche n\'est du type demandé', () async {
    final repo = FakeTaskRepository(Result.ok([_task('cardiologue', TaskType.rdv, null)]));

    final res = await makeListTasksOfType(repository: repo)(
      careRecipientId: 'proche-1',
      type: TaskType.depense,
    );

    expect(res.when(ok: (t) => t, err: (e) => fail('erreur inattendue : $e')), isEmpty);
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(AppErrorCode.unexpected, "Le planning n'a pas pu se charger. Réessaie.");
    final repo = FakeTaskRepository(const Result.err(error));

    final res = await makeListTasksOfType(repository: repo)(
      careRecipientId: 'proche-1',
      type: TaskType.depense,
    );

    expect(res.when(ok: (_) => null, err: (e) => e), same(error));
  });

  test('refuse une personne aidée vide sans appeler le repository', () async {
    final repo = FakeTaskRepository(const Result.ok([]));

    final res = await makeListTasksOfType(repository: repo)(
      careRecipientId: '',
      type: TaskType.depense,
    );

    expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.validation);
    expect(repo.calls, 0);
  });
}
