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
  test("calcule le compteur pour l'aidant principal du cercle", () async {
    final repo = FakeTaskRepository(Result.ok(_tasks))..principals = {'moi'};
    final res = await makeGetEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');

    final counter = res.when(ok: (c) => c, err: (e) => fail('erreur inattendue : $e'))!;
    expect(counter.shares, const [
      EquityShare(profileId: 'profil-mia', displayName: 'Mia', paidCents: 2300),
      EquityShare(profileId: 'moi', displayName: 'Moi', doneTasks: 1),
    ]);
    expect(repo.lastPrincipalCheck, ('proche-1', 'moi'));
  });

  test("ne rend aucun compteur à un membre qui n'est pas principal, sans lire les tâches", () async {
    final repo = FakeTaskRepository(Result.ok(_tasks));
    final res = await makeGetEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');

    expect(res.when(ok: (c) => c, err: (e) => e), isNull);
    expect(repo.calls, 0);
    expect(repo.payerLoads, 0);
  });

  test('ne rend aucun compteur hors connexion', () async {
    final repo = FakeTaskRepository(Result.ok(_tasks))..principals = {'moi'};
    final res = await makeGetEquityCounter(repository: repo, currentUserId: () => null)('proche-1');

    expect(res.when(ok: (c) => c, err: (e) => e), isNull);
    expect(repo.lastPrincipalCheck, isNull);
  });

  test('rend telle quelle une erreur de la vérification du rôle', () async {
    const error = AppError(AppErrorCode.unexpected, 'Le cercle ne répond pas.');
    final repo = FakeTaskRepository(Result.ok(_tasks))..principalError = error;
    final res = await makeGetEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');

    expect(res.when(ok: (c) => c, err: (e) => e), error);
  });

  test('rend telle quelle une erreur du chargement des membres ou des tâches', () async {
    const error = AppError(AppErrorCode.unexpected, "Le planning n'a pas pu se charger. Réessaie.");
    final membersFail = FakeTaskRepository(Result.ok(_tasks))
      ..principals = {'moi'}
      ..payers = const Result.err(error);
    final tasksFail = FakeTaskRepository(const Result.err(error))..principals = {'moi'};

    for (final repo in [membersFail, tasksFail]) {
      final res =
          await makeGetEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');
      expect(res.when(ok: (c) => c, err: (e) => e), error);
    }
  });
}
