import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/usecases/can_see_equity_counter.dart';

import 'fake_task_repository.dart';

void main() {
  test("l'aidant principal voit le compteur, sans lire ni les tâches ni les membres", () async {
    final repo = FakeTaskRepository(const Result.ok([]))..principals = {'moi'};
    final res = await makeCanSeeEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');

    expect(res.when(ok: (v) => v, err: (e) => e), isTrue);
    expect(repo.lastPrincipalCheck, ('proche-1', 'moi'));
    expect(repo.calls, 0);
    expect(repo.payerLoads, 0);
  });

  test("un membre qui n'est pas principal ne le voit pas", () async {
    final repo = FakeTaskRepository(const Result.ok([]))..principals = {'profil-mia'};
    final res = await makeCanSeeEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');

    expect(res.when(ok: (v) => v, err: (e) => e), isFalse);
    expect(repo.lastPrincipalCheck, ('proche-1', 'moi'));
  });

  test('sans session, personne ne le voit et le rôle ne se vérifie pas', () async {
    final repo = FakeTaskRepository(const Result.ok([]))..principals = {'moi'};
    final res = await makeCanSeeEquityCounter(repository: repo, currentUserId: () => null)('proche-1');

    expect(res.when(ok: (v) => v, err: (e) => e), isFalse);
    expect(repo.lastPrincipalCheck, isNull);
  });

  test("rend l'erreur de la vérification du rôle telle quelle", () async {
    const error = AppError(AppErrorCode.unexpected, 'Le cercle ne répond pas.');
    final repo = FakeTaskRepository(const Result.ok([]))
      ..principals = {'moi'}
      ..principalError = error;
    final res = await makeCanSeeEquityCounter(repository: repo, currentUserId: () => 'moi')('proche-1');

    expect(res.when(ok: (v) => v, err: (e) => e), error);
  });
}
