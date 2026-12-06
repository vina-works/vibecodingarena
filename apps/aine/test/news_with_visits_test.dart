import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_aine/news_with_visits.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_shared/vca_shared.dart';

JournalEntry _news(String id, DateTime day, DateTime createdAt) => JournalEntry(
  id: id,
  careRecipientId: 'cr-1',
  content: 'Nouvelle $id.',
  entryDate: day,
  createdAt: createdAt,
);

AgendaEntry _visit(
  String id,
  DateTime startsAt, {
  String title = 'Visite de Bob',
  String? location,
}) => AgendaEntry(
  registrationId: id,
  title: title,
  startsAt: startsAt,
  endsAt: startsAt.add(const Duration(hours: 1)),
  location: location,
  isVisit: true,
);

const _failure = AppError(AppErrorCode.unexpected, 'Cela a échoué.');

void main() {
  LoadElderJournal build({
    Result<ElderJournal>? journalResult,
    Result<List<AgendaEntry>> visits = const Result.ok([]),
    List<String>? visitCalls,
  }) => makeLoadNewsWithVisits(
    loadJournal: ({required careRecipientId}) async =>
        journalResult ??
        const Result.ok(ElderJournal(organizationName: null, entries: [])),
    listRecentVisits: ({required careRecipientId}) async {
      visitCalls?.add(careRecipientId);
      return visits;
    },
  );

  test('une visite passée devient une entrée « visite » du journal', () async {
    final calls = <String>[];
    final load = build(
      visits: Result.ok([
        _visit('r1', DateTime(2026, 12, 5, 15), location: 'Salon vert'),
      ]),
      visitCalls: calls,
    );

    final res = await load(careRecipientId: 'cr-1');

    final entries = res.when(
      ok: (j) => j.entries,
      err: (_) => <JournalEntry>[],
    );
    expect(calls, ['cr-1']);
    expect(entries, hasLength(1));
    expect(entries.single.isVisit, isTrue);
    expect(entries.single.id, 'visite-r1');
    expect(entries.single.careRecipientId, 'cr-1');
    expect(
      entries.single.content,
      'Visite de Bob, de 15 h à 16 h, Salon vert.',
    );
    expect(entries.single.entryDate, DateTime(2026, 12, 5));
  });

  test('sans lieu et avec des minutes : « de 9 h 05 à 10 h 05 »', () async {
    final load = build(
      visits: Result.ok([_visit('r1', DateTime(2026, 12, 5, 9, 5))]),
    );

    final res = await load(careRecipientId: 'cr-1');

    expect(
      res.when(ok: (j) => j.entries.single.content, err: (_) => ''),
      'Visite de Bob, de 9 h 05 à 10 h 05.',
    );
  });

  test('les visites se mêlent aux nouvelles, la plus récente d\'abord ; '
      "le nom de l'établissement est gardé", () async {
    final load = build(
      journalResult: Result.ok(
        ElderJournal(
          organizationName: 'EHPAD des Tilleuls',
          entries: [
            _news('n6', DateTime(2026, 12, 6), DateTime.utc(2026, 12, 6, 9)),
            _news('n3', DateTime(2026, 12, 3), DateTime.utc(2026, 12, 3, 9)),
          ],
        ),
      ),
      visits: Result.ok([_visit('r1', DateTime(2026, 12, 5, 15))]),
    );

    final res = await load(careRecipientId: 'cr-1');

    final journalResult = res.when(ok: (j) => j, err: (_) => null)!;
    expect(journalResult.organizationName, 'EHPAD des Tilleuls');
    expect(journalResult.entries.map((e) => e.id), ['n6', 'visite-r1', 'n3']);
  });

  test(
    'le même jour, une visite finie après la publication passe devant',
    () async {
      final load = build(
        journalResult: Result.ok(
          ElderJournal(
            organizationName: null,
            entries: [
              // Publiée à 9 h, avant la fin de la visite (16 h).
              _news('n5', DateTime(2026, 12, 5), DateTime(2026, 12, 5, 9)),
              // Publiée à 18 h, après la fin de la visite.
              _news('n5-soir', DateTime(2026, 12, 5), DateTime(2026, 12, 5, 18)),
            ],
          ),
        ),
        visits: Result.ok([_visit('r1', DateTime(2026, 12, 5, 15))]),
      );

      final res = await load(careRecipientId: 'cr-1');

      expect(
        res.when(ok: (j) => j.entries.map((e) => e.id).toList(), err: (_) => []),
        ['n5-soir', 'visite-r1', 'n5'],
      );
    },
  );

  test('hors EHPAD : les visites seules, sans établissement', () async {
    final load = build(
      visits: Result.ok([_visit('r1', DateTime(2026, 12, 5, 15))]),
    );

    final res = await load(careRecipientId: 'cr-1');

    final result = res.when(ok: (j) => j, err: (_) => null)!;
    expect(result.organizationName, isNull);
    expect(result.entries.map((e) => e.id), ['visite-r1']);
  });

  test(
    'les visites qui ne se chargent pas ne cachent pas les nouvelles',
    () async {
      final load = build(
        journalResult: Result.ok(
          ElderJournal(
            organizationName: 'EHPAD des Tilleuls',
            entries: [
              _news('n6', DateTime(2026, 12, 6), DateTime.utc(2026, 12, 6, 9)),
            ],
          ),
        ),
        visits: const Result.err(_failure),
      );

      final res = await load(careRecipientId: 'cr-1');

      expect(
        res.when(
          ok: (j) => j.entries.map((e) => e.id).toList(),
          err: (_) => [],
        ),
        ['n6'],
      );
    },
  );

  test("l'échec des nouvelles reste l'échec de l'écran", () async {
    final load = build(
      journalResult: const Result.err(_failure),
      visits: Result.ok([_visit('r1', DateTime(2026, 12, 5, 15))]),
    );

    final res = await load(careRecipientId: 'cr-1');

    expect(res.when(ok: (_) => null, err: (e) => e.message), 'Cela a échoué.');
  });
}
