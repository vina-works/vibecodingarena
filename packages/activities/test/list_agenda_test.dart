import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/agenda_entry.dart';
import 'package:vca_activities/src/domain/usecases/list_agenda.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_agenda_repository.dart';

final _now = DateTime(2026, 12, 6, 10, 30);

AgendaEntry _entry(String id, DateTime startsAt, {bool isVisit = false}) =>
    AgendaEntry(
      registrationId: id,
      title: isVisit ? 'Visite de Marie' : 'Atelier poterie',
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
      location: isVisit ? null : 'Salle des fêtes',
      isVisit: isVisit,
    );

AppError? _error(Result<List<AgendaEntry>> r) =>
    r.when(ok: (_) => null, err: (e) => e);

void main() {
  group('ListUpcomingAgenda', () {
    test(
      'demande ce qui finit à partir de maintenant, sans borne de fin',
      () async {
        final repo = FakeAgendaRepository(
          entries: [_entry('a', DateTime(2026, 12, 7, 15), isVisit: true)],
        );

        final res = await makeListUpcomingAgenda(
          repository: repo,
          now: () => _now,
        )(careRecipientId: ' cr-1 ');

        expect(res.isOk, isTrue);
        expect(repo.queries.single.careRecipientId, 'cr-1');
        expect(repo.queries.single.endsAfter, _now);
        expect(repo.queries.single.startsBefore, isNull);
        expect(
          res.when(ok: (e) => e.single.isVisit, err: (_) => false),
          isTrue,
        );
      },
    );

    test('une fiche non reliée est refusée sans appeler la base', () async {
      final repo = FakeAgendaRepository();

      final res = await makeListUpcomingAgenda(repository: repo)(
        careRecipientId: '  ',
      );

      expect(_error(res)?.code, AppErrorCode.validation);
      expect(repo.queries, isEmpty);
    });

    test("rend l'erreur du repository telle quelle", () async {
      const failure = AppError(AppErrorCode.unexpected, 'Panne.');
      final repo = FakeAgendaRepository(error: failure);

      final res = await makeListUpcomingAgenda(repository: repo)(
        careRecipientId: 'cr-1',
      );

      expect(_error(res), failure);
    });
  });

  group('ListTodayAgenda', () {
    test('borne la journée en jours civils, de minuit à minuit', () async {
      final repo = FakeAgendaRepository();

      await makeListTodayAgenda(repository: repo, now: () => _now)(
        careRecipientId: 'cr-1',
      );

      expect(repo.queries.single.endsAfter, DateTime(2026, 12, 6));
      expect(repo.queries.single.startsBefore, DateTime(2026, 12, 7));
    });

    test(
      'garde ce qui est déjà passé aujourd\'hui, écarte ce qui a commencé hier',
      () async {
        final repo = FakeAgendaRepository(
          entries: [
            _entry('hier-soir', DateTime(2026, 12, 5, 23, 30)),
            _entry('ce-matin', DateTime(2026, 12, 6, 9)),
            _entry('cet-apres-midi', DateTime(2026, 12, 6, 15), isVisit: true),
          ],
        );

        final res = await makeListTodayAgenda(
          repository: repo,
          now: () => _now,
        )(careRecipientId: 'cr-1');

        expect(
          res.when(
            ok: (e) => e.map((x) => x.registrationId).toList(),
            err: (_) => <String>[],
          ),
          ['ce-matin', 'cet-apres-midi'],
        );
      },
    );

    test('une fiche non reliée est refusée sans appeler la base', () async {
      final repo = FakeAgendaRepository();

      final res = await makeListTodayAgenda(repository: repo)(
        careRecipientId: '',
      );

      expect(_error(res)?.code, AppErrorCode.validation);
      expect(repo.queries, isEmpty);
    });
  });
}
