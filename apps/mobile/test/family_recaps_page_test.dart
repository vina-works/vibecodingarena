import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_mobile/family_recaps_page.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeRecapRepo implements RecapRepository {
  final List<RecapResident> residents = const [
    RecapResident(id: 'proche-1', fullName: 'Mamie Simone'),
    RecapResident(id: 'proche-2', fullName: 'Autre Proche'),
  ];

  final Map<String, List<MonthlyRecap>> recapsByRecipient = {
    'proche-1': [
      MonthlyRecap(
        id: 'rec-1',
        careRecipientId: 'proche-1',
        periodMonth: '2026-10',
        storagePath: 'proche-1/2026-10.pdf',
        title: "Carnet du mois d'octobre 2026",
        summaryStats: const RecapSummaryStats(
          activitiesCount: 3,
          attendedCount: 3,
          journalEntriesCount: 2,
          tasksDoneCount: 4,
          tasksTotalCount: 5,
        ),
        generatedAt: DateTime.utc(2026, 11, 1, 8),
      ),
      MonthlyRecap(
        id: 'rec-2',
        careRecipientId: 'proche-1',
        periodMonth: '2026-09',
        storagePath: 'proche-1/2026-09.pdf',
        title: 'Carnet du mois de septembre 2026',
        summaryStats: const RecapSummaryStats(
          activitiesCount: 2,
          attendedCount: 2,
        ),
        generatedAt: DateTime.utc(2026, 10, 1, 8),
      ),
    ],
    'proche-2': const [],
  };

  AppError? listError;
  AppError? generateError;
  AppError? downloadError;
  final List<String> generatedMonths = [];
  final List<String> requestedDownloadPaths = [];

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) async =>
      throw StateError('la page ne doit pas lister de résidents');

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) async {
    if (listError != null) return Result.err(listError!);
    return Result.ok(List.of(recapsByRecipient[careRecipientId] ?? const []));
  }

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) async {
    requestedDownloadPaths.add(storagePath);
    if (downloadError != null) return Result.err(downloadError!);
    return Result.ok('https://storage.test/$storagePath?token=signed');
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
    'la page charge et affiche les deux Carnets du proche (titres et périodes), sans demander de résident',
    (tester) async {
      final repo = _FakeRecapRepo();
      final useCases = _makeUseCases(repo);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyRecapsPage(
            careRecipientId: 'proche-1',
            useCases: useCases,
            now: () => DateTime.utc(2026, 12, 6),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Carnets du mois'), findsOneWidget);
      // Titres des deux carnets
      expect(find.text("Carnet du mois d'octobre 2026"), findsOneWidget);
      expect(find.text('Carnet du mois de septembre 2026'), findsOneWidget);
      // Périodes des deux carnets
      expect(find.text('Période : octobre 2026'), findsOneWidget);
      expect(find.text('Période : septembre 2026'), findsOneWidget);

      // Sans demander de résident (aucun sélecteur ni nom d'un autre proche à l'écran)
      expect(find.text('Résident'), findsNothing);
      expect(find.text('Autre Proche'), findsNothing);
    },
  );

  testWidgets(
    'un tap sur Ouvrir le PDF demande une URL signée et appelle le faux opener une seule fois avec cette URL',
    (tester) async {
      final repo = _FakeRecapRepo();
      final useCases = _makeUseCases(repo);
      final openedUrls = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyRecapsPage(
            careRecipientId: 'proche-1',
            useCases: useCases,
            onOpenUrl: (url) async {
              openedUrls.add(url);
              return true;
            },
            now: () => DateTime.utc(2026, 12, 6),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final openButtons = find.text('Ouvrir le PDF');
      expect(openButtons, findsWidgets);
      await tester.tap(openButtons.first);
      await tester.pumpAndSettle();

      expect(repo.requestedDownloadPaths, ['proche-1/2026-10.pdf']);
      expect(openedUrls, ['https://storage.test/proche-1/2026-10.pdf?token=signed']);
    },
  );

  testWidgets(
    'un tap sur Générer le carnet appelle le use case avec le careRecipientId de la page et le mois sélectionné (2026-11), met la liste à jour et affiche le message de succès contenant « Carnet du mois généré »',
    (tester) async {
      final repo = _FakeRecapRepo();
      final useCases = _makeUseCases(repo);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyRecapsPage(
            careRecipientId: 'proche-1',
            useCases: useCases,
            now: () => DateTime.utc(2026, 12, 6),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Générer le carnet'));
      await tester.pumpAndSettle();

      expect(repo.generatedMonths, ['proche-1:2026-11']);
      expect(find.textContaining('Carnet du mois généré'), findsOneWidget);
      expect(find.text('Carnet du mois de novembre 2026'), findsOneWidget);
      expect(find.text('Période : novembre 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'une erreur de chargement de la liste affiche le message d\'erreur lisible et la page ne plante pas',
    (tester) async {
      final repo = _FakeRecapRepo()
        ..listError = const AppError(
          AppErrorCode.unexpected,
          'Impossible de charger les Carnets du mois.',
        );
      final useCases = _makeUseCases(repo);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyRecapsPage(
            careRecipientId: 'proche-1',
            useCases: useCases,
            now: () => DateTime.utc(2026, 12, 6),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Impossible de charger les Carnets du mois.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'à 320 x 568 la page s\'affiche sans exception de débordement',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRecapRepo();
      final useCases = _makeUseCases(repo);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyRecapsPage(
            careRecipientId: 'proche-1',
            useCases: useCases,
            now: () => DateTime.utc(2026, 12, 6),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Carnets du mois'), findsOneWidget);
    },
  );

  testWidgets(
    'fermer la page pendant un chargement ne lève pas d\'exception quand la réponse arrive',
    (tester) async {
      final completer = Completer<Result<List<MonthlyRecap>>>();
      final repo = _PendingRecapsRepo(completer);
      final useCases = _makeUseCases(repo);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyRecapsPage(
            careRecipientId: 'proche-1',
            useCases: useCases,
          ),
        ),
      );
      await tester.pump();

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));

      completer.complete(Result.ok(const []));
      await tester.pump();

      expect(tester.takeException(), isNull);
    },
  );
}

class _PendingRecapsRepo implements RecapRepository {
  _PendingRecapsRepo(this._completer);

  final Completer<Result<List<MonthlyRecap>>> _completer;

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) =>
      _completer.future;

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) =>
      throw UnimplementedError();

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) =>
      throw UnimplementedError();

  @override
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  }) =>
      throw UnimplementedError();
}

