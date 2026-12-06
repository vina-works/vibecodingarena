import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/agenda_entry.dart';
import 'package:vca_activities/src/domain/usecases/list_recent_visits.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_agenda_repository.dart';

AgendaEntry _entry(
  String id,
  DateTime startsAt, {
  bool isVisit = true,
  Duration length = const Duration(hours: 1),
}) => AgendaEntry(
  registrationId: id,
  title: isVisit ? 'Visite de $id' : 'Atelier $id',
  startsAt: startsAt,
  endsAt: startsAt.add(length),
  location: null,
  isVisit: isVisit,
);

void main() {
  final now = DateTime(2026, 12, 6, 14, 30);

  test('refuse un identifiant vide sans interroger le repository', () async {
    final repo = FakeAgendaRepository();

    final res = await makeListRecentVisits(repository: repo, now: () => now)(
      careRecipientId: ' ',
    );

    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );
    expect(repo.queries, isEmpty);
  });

  test('lit les trente derniers jours civils, jusqu\'à maintenant', () async {
    final repo = FakeAgendaRepository();

    await makeListRecentVisits(repository: repo, now: () => now)(
      careRecipientId: ' cr-1 ',
    );

    expect(repo.queries.single.careRecipientId, 'cr-1');
    expect(repo.queries.single.endsAfter, DateTime(2026, 11, 6));
    expect(repo.queries.single.startsBefore, now);
  });

  test('ne garde que les visites finies, les plus récentes d\'abord', () async {
    final repo = FakeAgendaRepository(
      entries: [
        _entry('ada', DateTime(2026, 12, 1, 10)),
        _entry('atelier', DateTime(2026, 12, 3, 10), isVisit: false),
        _entry('bob', DateTime(2026, 12, 5, 15)),
        // Commencée, pas finie : elle reste dans « Prochaines visites ».
        _entry(
          'cleo',
          DateTime(2026, 12, 6, 14),
          length: const Duration(hours: 2),
        ),
      ],
    );

    final res = await makeListRecentVisits(repository: repo, now: () => now)(
      careRecipientId: 'cr-1',
    );

    expect(
      res.when(
        ok: (v) => v.map((e) => e.registrationId).toList(),
        err: (_) => [],
      ),
      ['bob', 'ada'],
    );
  });

  test("laisse passer l'erreur du repository", () async {
    final repo = FakeAgendaRepository(
      error: const AppError(AppErrorCode.unexpected, 'Votre agenda a échoué.'),
    );

    final res = await makeListRecentVisits(repository: repo, now: () => now)(
      careRecipientId: 'cr-1',
    );

    expect(
      res.when(ok: (_) => null, err: (e) => e.message),
      'Votre agenda a échoué.',
    );
  });
}
