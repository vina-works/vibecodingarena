import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/repositories/visit_cancellation_repository.dart';
import 'package:vca_activities/src/domain/usecases/cancel_visit.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeVisitCancellationRepository implements VisitCancellationRepository {
  Result<void> result = const Result.ok(null);
  final List<String> cancelled = [];

  @override
  Future<Result<void>> cancelVisit({required String registrationId}) async {
    cancelled.add(registrationId);
    return result;
  }
}

void main() {
  test('refuse un identifiant vide sans interroger le repository', () async {
    final repo = _FakeVisitCancellationRepository();

    final res = await makeCancelVisit(repository: repo)(registrationId: ' ');

    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );
    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      "Cette visite n'existe plus.",
    );
    expect(repo.cancelled, isEmpty);
  });

  test("annule la visite pour l'identifiant nettoyé", () async {
    final repo = _FakeVisitCancellationRepository();

    final res = await makeCancelVisit(repository: repo)(registrationId: ' r1 ');

    expect(res.isOk, isTrue);
    expect(repo.cancelled, ['r1']);
  });

  test("laisse passer l'erreur du repository", () async {
    final repo = _FakeVisitCancellationRepository()
      ..result = const Result.err(
        AppError(AppErrorCode.validation, 'Cette visite est déjà passée.'),
      );

    final res = await makeCancelVisit(repository: repo)(registrationId: 'r1');

    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      'Cette visite est déjà passée.',
    );
  });
}
