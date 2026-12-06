import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/upcoming_visit.dart';
import 'package:vca_activities/src/domain/repositories/upcoming_visits_repository.dart';
import 'package:vca_activities/src/domain/usecases/list_upcoming_visits.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeUpcomingVisitsRepository implements UpcomingVisitsRepository {
  Result<List<UpcomingVisit>> result = const Result.ok([]);
  final List<String> asked = [];

  @override
  Future<Result<List<UpcomingVisit>>> upcomingVisits({
    required String careRecipientId,
  }) async {
    asked.add(careRecipientId);
    return result;
  }
}

void main() {
  test('refuse un identifiant vide sans interroger le repository', () async {
    final repo = _FakeUpcomingVisitsRepository();
    final list = makeListUpcomingVisits(repository: repo);

    final res = await list(careRecipientId: '  ');

    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );
    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      "Votre compte n'est pas encore relié à votre fiche.",
    );
    expect(repo.asked, isEmpty);
  });

  test("rend les visites du repository pour l'identifiant nettoyé", () async {
    final repo = _FakeUpcomingVisitsRepository()
      ..result = Result.ok([
        UpcomingVisit(
          registrationId: 'reg-1',
          title: 'Visite de Bob',
          startsAt: DateTime(2026, 12, 10, 15),
          endsAt: DateTime(2026, 12, 10, 16),
          location: '',
        ),
      ]);
    final list = makeListUpcomingVisits(repository: repo);

    final res = await list(careRecipientId: ' cr-1 ');

    expect(repo.asked, ['cr-1']);
    expect(
      res.when(ok: (v) => v.single.title, err: (_) => null),
      'Visite de Bob',
    );
  });

  test("laisse passer l'erreur du repository", () async {
    final repo = _FakeUpcomingVisitsRepository()
      ..result = const Result.err(
        AppError(AppErrorCode.unexpected, 'Vos visites ne se chargent pas.'),
      );

    final res = await makeListUpcomingVisits(repository: repo)(
      careRecipientId: 'cr-1',
    );

    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      'Vos visites ne se chargent pas.',
    );
  });
}
