import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/domain/usecases/list_activities.dart';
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

  test('écarte une activité en cours, garde celle qui est terminée', () async {
    final repo = FakeActivityRepository(Result.ok([
      activity('En cours', _now.subtract(const Duration(hours: 1)), endsAt: _now.add(const Duration(hours: 1))),
      activity('Finit maintenant', _now.subtract(const Duration(hours: 1)), endsAt: _now),
      activity('Terminée', _now.subtract(const Duration(hours: 2)), endsAt: _now.subtract(const Duration(minutes: 1))),
    ]));

    final res = await makeListPastActivities(repository: repo, now: () => _now)();

    expect(_titles(res), ['Terminée']);
  });

  test('chaque activité est dans une seule des deux listes, fin connue ou non', () async {
    final all = [
      activity('En cours', _now.subtract(const Duration(hours: 1)), endsAt: _now.add(const Duration(hours: 1))),
      activity('Finit maintenant', _now.subtract(const Duration(minutes: 30)), endsAt: _now),
      activity('Terminée', _now.subtract(const Duration(hours: 2)), endsAt: _now.subtract(const Duration(minutes: 1))),
      activity('Sans fin, commence maintenant', _now),
      activity('Sans fin, commencée', _now.subtract(const Duration(minutes: 1))),
      activity('Demain', DateTime.utc(2026, 12, 6, 14), endsAt: DateTime.utc(2026, 12, 6, 16)),
    ];
    final repo = FakeActivityRepository(Result.ok(all));

    final upcoming = _titles(await makeListActivities(repository: repo, now: () => _now)());
    final past = _titles(await makeListPastActivities(repository: repo, now: () => _now)());

    expect(upcoming, ['En cours', 'Finit maintenant', 'Sans fin, commence maintenant', 'Demain']);
    expect(past, ['Sans fin, commencée', 'Terminée']);
    expect(upcoming.toSet().intersection(past.toSet()), isEmpty);
    expect({...upcoming, ...past}, {for (final a in all) a.title});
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
