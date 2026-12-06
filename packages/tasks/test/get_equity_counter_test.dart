import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/get_equity_counter.dart';

import 'fake_task_repository.dart';

final _tasks = [
  const Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Taxi',
      type: TaskType.depense,
      dueAt: null,
      status: TaskStatus.fait,
      assignedTo: 'moi',
      paidBy: 'profil-mia',
      amount: 23),
];

void main() {
  test('calcule le compteur pour tout membre du cercle, principal ou non', () async {
    final repo = FakeTaskRepository(Result.ok(_tasks));
    final res = await makeGetEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');

    final counter = res.when(ok: (c) => c, err: (e) => fail('erreur inattendue : $e'))!;
    expect(counter.shares, const [
      EquityShare(profileId: 'moi', displayName: 'Moi', doneTasks: 1),
      EquityShare(profileId: 'profil-mia', displayName: 'Mia', paidCents: 2300),
    ]);
    expect(repo.lastDoneRange, (null, null));
    expect(repo.lastPrincipalCheck, isNull);
  });

  test('ne lit que les tâches faites dans la période demandée', () async {
    final repo = FakeTaskRepository(Result.ok(_tasks));
    final period = EquityPeriod.month(DateTime(2026, 12, 6));
    await makeGetEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1',
        period: period);

    expect(repo.lastDoneRange, (DateTime(2026, 12), DateTime(2027)));
  });

  test('ne rend aucun compteur hors connexion, sans lire les tâches', () async {
    final repo = FakeTaskRepository(Result.ok(_tasks));
    final res = await makeGetEquityCounter(repository: repo, currentUserId: () => null)('proche-1');

    expect(res.when(ok: (c) => c, err: (e) => e), isNull);
    expect(repo.calls, 0);
    expect(repo.lastDoneRange, isNull);
  });

  test('rend telle quelle une erreur du chargement des membres ou des tâches', () async {
    const error = AppError(AppErrorCode.unexpected, "Le planning n'a pas pu se charger. Réessaie.");
    final membersFail = FakeTaskRepository(Result.ok(_tasks))..payers = const Result.err(error);
    final tasksFail = FakeTaskRepository(const Result.err(error));

    for (final repo in [membersFail, tasksFail]) {
      final res =
          await makeGetEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');
      expect(res.when(ok: (c) => c, err: (e) => e), error);
    }
  });
}
