import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/monthly_recap_card.dart';
import 'package:vca_aine/theme.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire enregistrant les appels.
class _FakeRecapRepository implements RecapRepository {
  _FakeRecapRepository({
    this.recapsResult = const Result.ok([]),
  });

  _FakeRecapRepository.pending(this.pendingRecaps);

  Completer<Result<List<MonthlyRecap>>>? pendingRecaps;
  Result<List<MonthlyRecap>> recapsResult = const Result.ok([]);
  Result<String> downloadUrlResult =
      const Result.ok('https://exemple.test/pdf-signe');

  int listCalls = 0;
  String? lastCareRecipientId;

  int downloadUrlCalls = 0;
  String? lastStoragePath;

  int generateCalls = 0;
  int listResidentsCalls = 0;

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) async {
    listCalls++;
    lastCareRecipientId = careRecipientId;
    final pending = pendingRecaps;
    if (pending != null) {
      return pending.future;
    }
    return recapsResult;
  }

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) async {
    downloadUrlCalls++;
    lastStoragePath = storagePath;
    return downloadUrlResult;
  }

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) async {
    listResidentsCalls++;
    return const Result.ok([]);
  }

  @override
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  }) async {
    generateCalls++;
    return const Result.err(
      AppError(AppErrorCode.unexpected, 'Inutile ici.'),
    );
  }
}

class _FakeRecapOpener {
  _FakeRecapOpener({this.response = true});

  bool response;
  final openedUrls = <String>[];

  Future<bool> open(String url) async {
    openedUrls.add(url);
    return response;
  }
}

RecapUseCases _buildUseCases(RecapRepository repository) {
  return RecapUseCases(
    listMonthlyRecaps: makeListMonthlyRecaps(repository: repository),
    getRecapDownloadUrl: makeGetRecapDownloadUrl(repository: repository),
    listEhpadResidents: makeListEhpadRecapResidents(repository: repository),
    generateMonthlyRecap: makeGenerateMonthlyRecap(repository: repository),
  );
}

final _recapNov = MonthlyRecap(
  id: 'recap-nov',
  careRecipientId: 'proche-1',
  periodMonth: '2026-11',
  storagePath: 'recaps/proche-1/2026-11.pdf',
  title: 'Carnet de novembre 2026',
  summaryStats: const RecapSummaryStats(),
  generatedAt: DateTime.utc(2026, 12, 1),
);

final _recapDec = MonthlyRecap(
  id: 'recap-dec',
  careRecipientId: 'proche-1',
  periodMonth: '2026-12',
  storagePath: 'recaps/proche-1/2026-12.pdf',
  title: 'Carnet de décembre 2026',
  summaryStats: const RecapSummaryStats(),
  generatedAt: DateTime.utc(2027, 1, 1),
);

void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pumpCard(
  WidgetTester tester, {
  required RecapUseCases recap,
  required RecapUrlOpener openRecapUrl,
  String careRecipientId = 'proche-1',
}) async {
  _tallScreen(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: readableTheme(),
      builder: (context, child) => ReadableTextScale(child: child!),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: MonthlyRecapCard(
            careRecipientId: careRecipientId,
            recap: recap,
            openRecapUrl: openRecapUrl,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'dernier carnet : affiche le titre du plus récent et son libellé de période',
    (tester) async {
      final repo = _FakeRecapRepository(
        recapsResult: Result.ok([_recapDec, _recapNov]),
      );
      final opener = _FakeRecapOpener();
      await _pumpCard(
        tester,
        recap: _buildUseCases(repo),
        openRecapUrl: opener.open,
      );

      expect(repo.lastCareRecipientId, 'proche-1');
      expect(find.text('Carnet de décembre 2026'), findsOneWidget);
      expect(find.text('Période : décembre 2026'), findsOneWidget);
      expect(find.text('Carnet de novembre 2026'), findsNothing);
    },
  );

  testWidgets(
    'ouverture en un tap : demande l\'URL signée et ouvre le PDF avec bouton >= 64 px',
    (tester) async {
      final repo = _FakeRecapRepository(
        recapsResult: Result.ok([_recapDec, _recapNov]),
      );
      final opener = _FakeRecapOpener();
      await _pumpCard(
        tester,
        recap: _buildUseCases(repo),
        openRecapUrl: opener.open,
      );

      final openButton =
          find.widgetWithText(FilledButton, 'Ouvrir mon Carnet du mois');
      expect(openButton, findsOneWidget);

      final size = tester.getSize(openButton);
      expect(size.height, greaterThanOrEqualTo(minTapTarget));

      await tester.tap(openButton);
      await tester.pumpAndSettle();

      expect(repo.downloadUrlCalls, 1);
      expect(repo.lastStoragePath, _recapDec.storagePath);
      expect(opener.openedUrls, ['https://exemple.test/pdf-signe']);
    },
  );

  testWidgets(
    'aucun carnet : ne rend rien de visible sans bouton ni titre',
    (tester) async {
      final repo = _FakeRecapRepository(
        recapsResult: const Result.ok(<MonthlyRecap>[]),
      );
      final opener = _FakeRecapOpener();
      await _pumpCard(
        tester,
        recap: _buildUseCases(repo),
        openRecapUrl: opener.open,
      );

      expect(find.text('Ouvrir mon Carnet du mois'), findsNothing);
      expect(find.textContaining('Carnet'), findsNothing);
      expect(find.byType(Card), findsNothing);
    },
  );

  testWidgets(
    'échec de chargement : message clair et réessai fonctionnel',
    (tester) async {
      final repo = _FakeRecapRepository(
        recapsResult: const Result.err(
          AppError(AppErrorCode.unexpected, 'injoignable'),
        ),
      );
      final opener = _FakeRecapOpener();
      await _pumpCard(
        tester,
        recap: _buildUseCases(repo),
        openRecapUrl: opener.open,
      );

      expect(find.text(monthlyRecapLoadErrorMessage), findsOneWidget);
      final retryButton = find.widgetWithText(FilledButton, 'Réessayer');
      expect(retryButton, findsOneWidget);

      repo.recapsResult = Result.ok([_recapDec]);
      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(repo.listCalls, 2);
      expect(find.text('Carnet de décembre 2026'), findsOneWidget);
      expect(find.text(monthlyRecapLoadErrorMessage), findsNothing);
    },
  );

  testWidgets(
    'échec d\'ouverture : le message bloqué s\'affiche sans exception',
    (tester) async {
      final repo = _FakeRecapRepository(
        recapsResult: Result.ok([_recapDec]),
      );
      final opener = _FakeRecapOpener(response: false);
      await _pumpCard(
        tester,
        recap: _buildUseCases(repo),
        openRecapUrl: opener.open,
      );

      final openButton = find.text('Ouvrir mon Carnet du mois');
      expect(openButton, findsOneWidget);

      await tester.tap(openButton);
      await tester.pumpAndSettle();

      expect(
        find.textContaining("a bloqué l'ouverture du PDF"),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'aucune action de génération : aucun bouton ni appel à generateMonthlyRecap',
    (tester) async {
      final repo = _FakeRecapRepository(
        recapsResult: Result.ok([_recapDec]),
      );
      final opener = _FakeRecapOpener();
      await _pumpCard(
        tester,
        recap: _buildUseCases(repo),
        openRecapUrl: opener.open,
      );

      expect(find.textContaining('Générer'), findsNothing);
      expect(repo.generateCalls, 0);
    },
  );

  testWidgets(
    'démontée pendant le chargement : aucun contrôleur libéré trop tôt',
    (tester) async {
      _tallScreen(tester);
      final pending = Completer<Result<List<MonthlyRecap>>>();
      final repo = _FakeRecapRepository.pending(pending);
      final opener = _FakeRecapOpener();
      await tester.pumpWidget(
        MaterialApp(
          theme: readableTheme(),
          builder: (context, child) => ReadableTextScale(child: child!),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: MonthlyRecapCard(
                careRecipientId: 'proche-1',
                recap: _buildUseCases(repo),
                openRecapUrl: opener.open,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      pending.complete(Result.ok([_recapDec]));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
