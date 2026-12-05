import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/domain/usecases/list_past_activities.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_activity_repository.dart';

final _now = DateTime.utc(2026, 12, 5, 10);

List<String> _titles(Result<List<Activity>> r) =>
    r.when(ok: (list) => [for (final a in list) a.title], err: (e) => fail('erreur inattendue : $e'));

void main() {
  test('garde les activités passées, la plus récente en premier', () async {
    final repo = FakeActivityRepository(Result.ok([
      activity('Il y a un mois', DateTime.utc(2026, 11, 5)),
      activity('Demain', DateTime.utc(2026, 12, 6, 14)),
      activity('Il y a une minute', _now.subtract(const Duration(minutes: 1))),
      activity('Maintenant', _now),
      activity('Hier', DateTime.utc(2026, 12, 4, 10)),
    ]));

    final res = await makeListPastActivities(repository: repo, now: () => _now)();

    expect(_titles(res), ['Il y a une minute', 'Hier', 'Il y a un mois']);
    expect(repo.lastBefore, _now);
  });

  test('garde les photos de chaque activité', () async {
    final repo = FakeActivityRepository(Result.ok([
      activity('Loto', DateTime.utc(2026, 12, 1), photos: ['https://example.test/1.jpg']),
    ]));

    final res = await makeListPastActivities(repository: repo, now: () => _now)();

    expect(res.when(ok: (list) => list.single.photos, err: (e) => fail('$e')), ['https://example.test/1.jpg']);
  });

  test('transmet l\'erreur du repository', () async {
    const error = AppError(AppErrorCode.unexpected, "Les activités n'ont pas pu se charger. Réessaie.");
    final repo = FakeActivityRepository(const Result.err(error));

    final res = await makeListPastActivities(repository: repo, now: () => _now)();

    expect(res.when(ok: (_) => null, err: (e) => e), same(error));
  });
}
