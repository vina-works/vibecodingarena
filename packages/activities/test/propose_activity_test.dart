import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/usecases/propose_activity.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_registration_repository.dart';

AppError? _error(Result<void> r) => r.when(ok: (_) => null, err: (e) => e);

void main() {
  test('crée une inscription pour le proche', () async {
    final repo = FakeRegistrationRepository();

    final res = await makeProposeActivity(repository: repo)(activityId: 'a-1', careRecipientId: 'proche-1');

    expect(res.isOk, isTrue);
    expect(repo.registrations, {'a-1/proche-1'});
  });

  test('refuse une seconde proposition pour la même activité et le même proche', () async {
    final repo = FakeRegistrationRepository();
    final propose = makeProposeActivity(repository: repo);

    await propose(activityId: 'a-1', careRecipientId: 'proche-1');
    final res = await propose(activityId: 'a-1', careRecipientId: 'proche-1');
    final other = await propose(activityId: 'a-1', careRecipientId: 'proche-2');

    expect(_error(res)?.code, AppErrorCode.conflict);
    expect(_error(res)?.message, 'Tu as déjà proposé cette activité à ton proche.');
    expect(other.isOk, isTrue);
    expect(repo.registrations, {'a-1/proche-1', 'a-1/proche-2'});
  });

  test('demande de choisir un proche sans appeler la base', () async {
    final repo = FakeRegistrationRepository();

    final res = await makeProposeActivity(repository: repo)(activityId: 'a-1', careRecipientId: '');

    expect(_error(res)?.code, AppErrorCode.validation);
    expect(_error(res)?.message, "Choisis d'abord ton proche dans l'onglet Cercle.");
    expect(repo.proposeCalls, 0);
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(AppErrorCode.unexpected, "La proposition n'a pas pu partir. Réessaie.");
    final repo = FakeRegistrationRepository(failure: error);

    final res = await makeProposeActivity(repository: repo)(activityId: 'a-1', careRecipientId: 'proche-1');

    expect(_error(res), same(error));
  });
}
