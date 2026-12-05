import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/usecases/list_payers.dart';

import 'fake_task_repository.dart';

void main() {
  test('liste les payeurs possibles du cercle de la personne aidée', () async {
    final repo = FakeTaskRepository(const Result.ok([]));
    final res = await makeListPayers(repository: repo)('proche-1');
    expect(res.when(ok: (payers) => payers, err: (e) => e), const [
      Payer(profileId: 'moi', displayName: 'Moi'),
      Payer(profileId: 'profil-mia', displayName: 'Mia'),
    ]);
    expect(repo.lastCareRecipientId, 'proche-1');
  });

  test("rend l'erreur du repository telle quelle", () async {
    const error = AppError(AppErrorCode.unexpected, "Le cercle n'a pas pu se charger. Réessaie.");
    final repo = FakeTaskRepository(const Result.ok([]))..payers = const Result.err(error);
    final res = await makeListPayers(repository: repo)('proche-1');
    expect(res.when(ok: (payers) => payers, err: (e) => e), error);
  });
}
