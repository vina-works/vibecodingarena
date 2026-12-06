import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

MonthlyRecap _recap(String careRecipientId, String periodMonth) => MonthlyRecap(
      id: 'rec-$careRecipientId-$periodMonth',
      careRecipientId: careRecipientId,
      periodMonth: periodMonth,
      storagePath: '$careRecipientId/$periodMonth.pdf',
      title: 'Carnet $careRecipientId $periodMonth',
      summaryStats: const RecapSummaryStats(),
      generatedAt: DateTime.utc(2026, 12, 1, 6),
    );

/// Faux repository dont chaque réponse attend qu'on la libère : il permet de
/// rejouer l'ordre d'arrivée des réponses réseau.
class _ControlledRepo implements RecapRepository {
  final Map<String, Completer<Result<List<MonthlyRecap>>>> pendingLists = {};
  Completer<Result<MonthlyRecap>>? pendingGenerate;

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) async =>
      const Result.ok([
        RecapResident(id: 'cr-1', fullName: 'Simone Martin'),
        RecapResident(id: 'cr-2', fullName: 'Paul Durand'),
      ]);

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) {
    final completer = Completer<Result<List<MonthlyRecap>>>();
    pendingLists[careRecipientId] = completer;
    return completer.future;
  }

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) async =>
      Result.ok('https://storage.test/$storagePath?token=abc');

  @override
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  }) {
    pendingGenerate = Completer<Result<MonthlyRecap>>();
    return pendingGenerate!.future;
  }
}

RecapUseCases _useCases(RecapRepository repo) => RecapUseCases(
      listEhpadResidents: makeListEhpadRecapResidents(repository: repo),
      listMonthlyRecaps: makeListMonthlyRecaps(repository: repo),
      getRecapDownloadUrl: makeGetRecapDownloadUrl(repository: repo),
      generateMonthlyRecap: makeGenerateMonthlyRecap(repository: repo),
    );

void main() {
  test(
      'une génération qui finit après un changement de résident ne touche pas '
      'la liste du nouveau résident', () async {
    final repo = _ControlledRepo();
    final controller =
        RecapController(_useCases(repo), now: () => DateTime.utc(2026, 12, 6));

    final firstLoad = controller.loadRecaps('cr-1');
    repo.pendingLists['cr-1']!.complete(const Result.ok([]));
    await firstLoad;

    final generation = controller.generateSelectedMonth();
    final switchToPaul = controller.selectResident('cr-2');
    repo.pendingLists['cr-2']!.complete(Result.ok([_recap('cr-2', '2026-10')]));
    await switchToPaul;

    repo.pendingGenerate!.complete(Result.ok(_recap('cr-1', '2026-11')));
    await generation;

    expect(controller.selectedResidentId, 'cr-2');
    expect(
      controller.recaps.map((r) => r.careRecipientId),
      everyElement('cr-2'),
    );
    expect(controller.notice, isNull);
    expect(controller.generating, isFalse);
  });

  test(
      'une liste qui arrive après celle du résident suivant ne la remplace pas',
      () async {
    final repo = _ControlledRepo();
    final controller =
        RecapController(_useCases(repo), now: () => DateTime.utc(2026, 12, 6));

    final loadSimone = controller.selectResident('cr-1');
    final loadPaul = controller.selectResident('cr-2');
    repo.pendingLists['cr-2']!.complete(Result.ok([_recap('cr-2', '2026-10')]));
    await loadPaul;
    repo.pendingLists['cr-1']!.complete(Result.ok([_recap('cr-1', '2026-11')]));
    await loadSimone;

    expect(controller.selectedResidentId, 'cr-2');
    expect(controller.recaps.single.careRecipientId, 'cr-2');
    expect(controller.loadingRecaps, isFalse);
  });

  testWidgets(
      'si le navigateur bloque l ouverture, un bouton rouvre le lien déjà signé',
      (tester) async {
    final repo = _ControlledRepo();
    final controller =
        RecapController(_useCases(repo), now: () => DateTime.utc(2026, 12, 6));
    final opened = <String>[];
    var allowOpen = false;
    Future<bool> opener(String url) async {
      opened.add(url);
      return allowOpen;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MonthlyRecapsSection(
              controller: controller,
              careRecipientId: 'cr-1',
              onOpenUrl: opener,
            ),
          ),
        ),
      ),
    );
    final load = controller.loadRecaps('cr-1');
    repo.pendingLists['cr-1']!.complete(Result.ok([_recap('cr-1', '2026-11')]));
    await load;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ouvrir le PDF'));
    await tester.pumpAndSettle();
    expect(opened, ['https://storage.test/cr-1/2026-11.pdf?token=abc']);
    expect(controller.readyUrl, 'https://storage.test/cr-1/2026-11.pdf?token=abc');

    allowOpen = true;
    await tester.tap(find.text('Ouvrir le lien'));
    await tester.pumpAndSettle();
    expect(opened, [
      'https://storage.test/cr-1/2026-11.pdf?token=abc',
      'https://storage.test/cr-1/2026-11.pdf?token=abc',
    ]);
    expect(find.text('Ouvrir le lien'), findsNothing);
  });
}
