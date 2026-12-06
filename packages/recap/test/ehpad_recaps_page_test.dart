import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeRecapRepo implements RecapRepository {
  final List<RecapResident> residents = const [
    RecapResident(
      id: 'cr-1',
      fullName: 'Simone Martin',
      photoPath: 'cr-1/photo.jpg',
      photoUrl: 'https://storage.test/simone.jpg',
    ),
    RecapResident(id: 'cr-2', fullName: 'Paul Durand'),
  ];

  final Map<String, List<MonthlyRecap>> recapsByRecipient = {
    'cr-1': [
      MonthlyRecap(
        id: 'rec-1',
        careRecipientId: 'cr-1',
        periodMonth: '2026-11',
        storagePath: 'cr-1/2026-11.pdf',
        title: 'Carnet du mois de novembre 2026 : Simone Martin',
        summaryStats: const RecapSummaryStats(
          activitiesCount: 2,
          attendedCount: 2,
          journalEntriesCount: 1,
          tasksDoneCount: 3,
          tasksTotalCount: 3,
          circleMembersCount: 2,
        ),
        generatedAt: DateTime.utc(2026, 12, 1, 6),
      ),
    ],
    'cr-2': const [],
  };

  AppError? generateError;
  AppError? downloadError;
  final List<String> generatedMonths = [];

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) async =>
      Result.ok(residents);

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) async =>
      Result.ok(List.of(recapsByRecipient[careRecipientId] ?? const []));

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) async {
    if (downloadError != null) return Result.err(downloadError!);
    return Result.ok('https://storage.test/$storagePath?token=abc');
  }

  @override
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  }) async {
    if (generateError != null) return Result.err(generateError!);
    generatedMonths.add('$careRecipientId:$periodMonth');
    final created = MonthlyRecap(
      id: 'rec-$careRecipientId-$periodMonth',
      careRecipientId: careRecipientId,
      periodMonth: periodMonth,
      storagePath: '$careRecipientId/$periodMonth.pdf',
      title: 'Carnet du mois de ${formatFrenchPeriodMonth(periodMonth)}',
      summaryStats: const RecapSummaryStats(activitiesCount: 1, attendedCount: 1),
      generatedAt: DateTime.utc(2026, 12, 6, 9),
    );
    recapsByRecipient[careRecipientId] = [
      created,
      ...(recapsByRecipient[careRecipientId] ?? const [])
          .where((r) => r.periodMonth != periodMonth),
    ];
    return Result.ok(created);
  }
}

RecapUseCases _makeUseCases(RecapRepository repo) => RecapUseCases(
      listEhpadResidents: makeListEhpadRecapResidents(repository: repo),
      listMonthlyRecaps: makeListMonthlyRecaps(repository: repo),
      getRecapDownloadUrl: makeGetRecapDownloadUrl(repository: repo),
      generateMonthlyRecap: makeGenerateMonthlyRecap(repository: repo),
    );

void main() {
  testWidgets(
    'EhpadRecapsPage affiche les carnets du résident, permet d ouvrir le PDF et d en générer un',
    (tester) async {
      final repo = _FakeRecapRepo();
      final controller = RecapController(
        _makeUseCases(repo),
        now: () => DateTime.utc(2026, 12, 6),
      );
      final openedUrls = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EhpadRecapsPage(
              ehpadId: 'ehpad-1',
              ehpadName: 'EHPAD Les Mimosas',
              controller: controller,
              onOpenUrl: (url) async {
                openedUrls.add(url);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Carnets du mois'), findsOneWidget);
      expect(find.text('Simone Martin'), findsOneWidget);
      expect(
        find.text('Carnet du mois de novembre 2026 : Simone Martin'),
        findsOneWidget,
      );

      // Ouverture du PDF
      await tester.tap(find.text('Ouvrir le PDF'));
      await tester.pumpAndSettle();
      expect(openedUrls, ['https://storage.test/cr-1/2026-11.pdf?token=abc']);

      // Génération à la demande
      await tester.tap(find.text('Générer le carnet'));
      await tester.pumpAndSettle();
      expect(repo.generatedMonths, ['cr-1:2026-11']);
      expect(find.textContaining('Carnet du mois généré'), findsOneWidget);
    },
  );

  testWidgets(
    'EhpadRecapsPage affiche un état vide pour un résident sans carnet et affiche les erreurs',
    (tester) async {
      final repo = _FakeRecapRepo()
        ..generateError = const AppError(
          AppErrorCode.forbidden,
          'Accès refusé pour ce résident.',
        );
      final controller = RecapController(
        _makeUseCases(repo),
        now: () => DateTime.utc(2026, 12, 6),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EhpadRecapsPage(
              ehpadId: 'ehpad-1',
              ehpadName: 'EHPAD Les Mimosas',
              controller: controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Change de résident vers Paul Durand (sans carnet)
      await controller.selectResident('cr-2');
      await tester.pumpAndSettle();
      expect(find.textContaining('Aucun Carnet du mois'), findsOneWidget);

      // Tente de générer malgré l'erreur repo
      await tester.tap(find.text('Générer le carnet'));
      await tester.pumpAndSettle();
      expect(find.text('Accès refusé pour ce résident.'), findsOneWidget);
    },
  );

  testWidgets(
    'EhpadRecapsPage affiche les avatars ou initiales des résidents',
    (tester) async {
      final repo = _FakeRecapRepo();
      final controller = RecapController(
        _makeUseCases(repo),
        now: () => DateTime.utc(2026, 12, 6),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EhpadRecapsPage(
              ehpadId: 'ehpad-1',
              ehpadName: 'EHPAD Les Mimosas',
              controller: controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(CircleAvatar), findsWidgets);
      expect(find.byType(Image), findsOneWidget);

      await controller.selectResident('cr-2');
      await tester.pumpAndSettle();
      expect(find.text('PD'), findsWidgets);
    },
  );
}
