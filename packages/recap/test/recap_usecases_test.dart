import 'package:flutter_test/flutter_test.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeRecapRepository implements RecapRepository {
  List<RecapResident> residents = const [
    RecapResident(id: 'cr-1', fullName: 'Simone Martin'),
  ];
  List<MonthlyRecap> recaps = [
    MonthlyRecap(
      id: 'rec-1',
      careRecipientId: 'cr-1',
      periodMonth: '2026-11',
      storagePath: 'cr-1/2026-11.pdf',
      title: 'Carnet du mois de novembre 2026 : Simone Martin',
      summaryStats: const RecapSummaryStats(
        activitiesCount: 3,
        attendedCount: 2,
        photosCount: 1,
        journalEntriesCount: 2,
        tasksDoneCount: 4,
        tasksTotalCount: 5,
        circleMembersCount: 3,
        topThemes: ['Musique', 'Peinture'],
      ),
      generatedAt: DateTime.utc(2026, 12, 1, 6),
    ),
  ];
  AppError? nextError;
  String signedUrl = 'https://storage.test/signed/cr-1/2026-11.pdf';
  int generateCalls = 0;

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) async {
    if (nextError != null) return Result.err(nextError!);
    return Result.ok(residents);
  }

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) async {
    if (nextError != null) return Result.err(nextError!);
    return Result.ok(
      recaps.where((r) => r.careRecipientId == careRecipientId).toList(),
    );
  }

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) async {
    if (nextError != null) return Result.err(nextError!);
    return Result.ok(signedUrl);
  }

  @override
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  }) async {
    generateCalls++;
    if (nextError != null) return Result.err(nextError!);
    return Result.ok(
      MonthlyRecap(
        id: 'rec-$periodMonth',
        careRecipientId: careRecipientId,
        periodMonth: periodMonth,
        storagePath: '$careRecipientId/$periodMonth.pdf',
        title: 'Carnet du mois : $periodMonth',
        summaryStats: const RecapSummaryStats(),
        generatedAt: DateTime.utc(2026, 12, 6, 9),
      ),
    );
  }
}

void main() {
  group('Validation et formatage des périodes', () {
    test('isValidPeriodMonth accepte AAAA-MM valide et refuse les autres', () {
      expect(isValidPeriodMonth('2026-01'), isTrue);
      expect(isValidPeriodMonth('2026-12'), isTrue);
      expect(isValidPeriodMonth('2026-00'), isFalse);
      expect(isValidPeriodMonth('2026-13'), isFalse);
      expect(isValidPeriodMonth('26-11'), isFalse);
      expect(isValidPeriodMonth(''), isFalse);
    });

    test('previousPeriodMonth calcule le mois précédent et gère janvier', () {
      expect(previousPeriodMonth(DateTime.utc(2026, 12, 6)), '2026-11');
      expect(previousPeriodMonth(DateTime.utc(2026, 1, 1)), '2025-12');
    });

    test('formatFrenchPeriodMonth formate un mois lisible en français', () {
      expect(formatFrenchPeriodMonth('2026-11'), 'novembre 2026');
      expect(formatFrenchPeriodMonth('2026-02'), 'février 2026');
    });
  });

  group('Use cases vca_recap', () {
    test('listEhpadRecapResidents refuse un identifiant vide', () async {
      final repo = _FakeRecapRepository();
      final usecase = makeListEhpadRecapResidents(repository: repo);

      final invalid = await usecase(ehpadId: '   ');
      expect(invalid, isA<Err<List<RecapResident>>>());
      expect((invalid as Err).error.code, AppErrorCode.validation);

      final ok = await usecase(ehpadId: 'ehpad-1');
      expect(ok, isA<Ok<List<RecapResident>>>());
      expect((ok as Ok<List<RecapResident>>).value.length, 1);
    });

    test('listMonthlyRecaps valide careRecipientId et renvoie la liste', () async {
      final repo = _FakeRecapRepository();
      final usecase = makeListMonthlyRecaps(repository: repo);

      final invalid = await usecase(careRecipientId: '');
      expect(invalid, isA<Err<List<MonthlyRecap>>>());
      expect((invalid as Err).error.code, AppErrorCode.validation);

      final ok = await usecase(careRecipientId: 'cr-1');
      expect(ok, isA<Ok<List<MonthlyRecap>>>());
      expect((ok as Ok<List<MonthlyRecap>>).value.single.periodLabel, 'novembre 2026');
    });

    test('getRecapDownloadUrl valide storagePath et retourne le lien signé', () async {
      final repo = _FakeRecapRepository();
      final usecase = makeGetRecapDownloadUrl(repository: repo);

      final invalid = await usecase(storagePath: ' ');
      expect(invalid, isA<Err<String>>());
      expect((invalid as Err).error.code, AppErrorCode.validation);

      final ok = await usecase(storagePath: 'cr-1/2026-11.pdf');
      expect((ok as Ok<String>).value, 'https://storage.test/signed/cr-1/2026-11.pdf');
    });

    test('generateMonthlyRecap bloque un mois invalide avant appel repo', () async {
      final repo = _FakeRecapRepository();
      final usecase = makeGenerateMonthlyRecap(repository: repo);

      final badMonth = await usecase(
        careRecipientId: 'cr-1',
        periodMonth: '2026-13',
      );
      expect(badMonth, isA<Err<MonthlyRecap>>());
      expect((badMonth as Err).error.code, AppErrorCode.validation);
      expect(repo.generateCalls, 0);

      final badRecipient = await usecase(
        careRecipientId: '',
        periodMonth: '2026-11',
      );
      expect(badRecipient, isA<Err<MonthlyRecap>>());
      expect(repo.generateCalls, 0);

      final ok = await usecase(
        careRecipientId: 'cr-1',
        periodMonth: '2026-10',
      );
      expect(ok, isA<Ok<MonthlyRecap>>());
      expect((ok as Ok<MonthlyRecap>).value.storagePath, 'cr-1/2026-10.pdf');
      expect(repo.generateCalls, 1);
    });

    test('propage une erreur repository sans lever d exception', () async {
      final repo = _FakeRecapRepository()
        ..nextError = const AppError(
          AppErrorCode.forbidden,
          'Accès refusé.',
        );
      final usecase = makeListMonthlyRecaps(repository: repo);
      final res = await usecase(careRecipientId: 'cr-1');
      expect(res, isA<Err<List<MonthlyRecap>>>());
      expect((res as Err).error.code, AppErrorCode.forbidden);
    });
  });

  group('Parsing monthlyRecapFromRow', () {
    test('parse une ligne complète et tolère des stats partielles ou absentes', () {
      final full = monthlyRecapFromRow({
        'id': 'r1',
        'care_recipient_id': 'cr-1',
        'period_month': '2026-11',
        'storage_path': 'cr-1/2026-11.pdf',
        'title': 'Carnet novembre',
        'summary_stats': {
          'activities_count': 4,
          'attended_count': 3,
          'photos_count': 2,
          'journal_entries_count': 1,
          'tasks_done_count': 5,
          'tasks_total_count': 6,
          'circle_members_count': 2,
          'top_themes': ['Jeux', 'Chant'],
        },
        'generated_at': '2026-12-01T06:00:00Z',
      });
      expect(full.summaryStats.activitiesCount, 4);
      expect(full.summaryStats.topThemes, ['Jeux', 'Chant']);

      final partial = monthlyRecapFromRow({
        'id': 'r2',
        'care_recipient_id': 'cr-1',
        'period_month': '2026-10',
        'storage_path': 'cr-1/2026-10.pdf',
        'title': 'Carnet octobre',
        'summary_stats': null,
        'generated_at': '2026-11-01T06:00:00Z',
      });
      expect(partial.summaryStats.activitiesCount, 0);
      expect(partial.summaryStats.topThemes, isEmpty);
    });
  });
}
