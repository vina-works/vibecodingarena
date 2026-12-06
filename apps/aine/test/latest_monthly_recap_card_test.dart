import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/latest_monthly_recap_card.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

const _careRecipientId = 'proche-1';

/// Messages du package, écrits pour l'Espace partenaire (tutoiement,
/// génération) : l'app Aîné ne doit jamais les montrer.
const _packageMessage =
    'Choisis une personne aidée pour voir ses Carnets du mois.';
const _packageUrlMessage = 'Chemin du fichier PDF manquant.';

MonthlyRecap _recap(
  String periodMonth, {
  String careRecipientId = _careRecipientId,
}) => MonthlyRecap(
  id: 'recap-$careRecipientId-$periodMonth',
  careRecipientId: careRecipientId,
  periodMonth: periodMonth,
  storagePath: '$careRecipientId/$periodMonth.pdf',
  title: 'Carnet $periodMonth',
  summaryStats: const RecapSummaryStats(),
  generatedAt: DateTime.utc(2026, 12, 1),
);

class _FakeBackend {
  _FakeBackend({this.recaps = const [], this.listFailure});

  List<MonthlyRecap> recaps;
  AppError? listFailure;
  AppError? urlFailure;
  bool canOpen = true;

  /// Posé pour retarder la demande d'adresse : deux appuis pendant l'attente
  /// ne doivent lancer qu'une ouverture.
  Completer<void>? urlGate;

  int listCalls = 0;
  final listedIds = <String>[];
  final requestedPaths = <String>[];
  final openedUrls = <String>[];

  Future<Result<List<MonthlyRecap>>> list({
    required String careRecipientId,
  }) async {
    listCalls++;
    listedIds.add(careRecipientId);
    final failure = listFailure;
    if (failure != null) return Result.err(failure);
    return Result.ok(recaps);
  }

  Future<Result<String>> url({required String storagePath}) async {
    requestedPaths.add(storagePath);
    if (urlGate != null) await urlGate!.future;
    final failure = urlFailure;
    if (failure != null) return Result.err(failure);
    return Result.ok('https://signed.example.test/$storagePath?token=abc');
  }

  Future<bool> open(String url) async {
    openedUrls.add(url);
    return canOpen;
  }
}

Widget _card(
  _FakeBackend backend, {
  String careRecipientId = _careRecipientId,
}) {
  return MaterialApp(
    theme: buildSimoneTheme(taille: SimoneTaille.senior),
    home: Scaffold(
      body: SingleChildScrollView(
        child: LatestMonthlyRecapCard(
          careRecipientId: careRecipientId,
          listMonthlyRecaps: backend.list,
          getRecapDownloadUrl: backend.url,
          openUrl: backend.open,
        ),
      ),
    ),
  );
}

Future<void> _show(
  WidgetTester tester,
  _FakeBackend backend, {
  String careRecipientId = _careRecipientId,
}) async {
  await tester.pumpWidget(_card(backend, careRecipientId: careRecipientId));
  await tester.pumpAndSettle();
}

Finder get _openButton =>
    find.widgetWithText(FilledButton, 'Ouvrir mon carnet');

const _openFailed =
    "Votre carnet n'a pas pu s'ouvrir. Réessayez dans un instant.";

void main() {
  testWidgets('le carnet le plus récent est annoncé avec son mois', (
    tester,
  ) async {
    final backend = _FakeBackend(
      recaps: [_recap('2026-09'), _recap('2026-11'), _recap('2026-10')],
    );
    await _show(tester, backend);

    expect(backend.listedIds, [_careRecipientId]);
    expect(find.text('Votre carnet du mois'), findsOneWidget);
    expect(find.text('novembre 2026'), findsOneWidget);
    expect(find.text('septembre 2026'), findsNothing);
    expect(_openButton, findsOneWidget);
  });

  testWidgets('seul le carnet de la personne liée est montré', (tester) async {
    final backend = _FakeBackend(
      recaps: [
        _recap('2026-12', careRecipientId: 'autre-cercle'),
        _recap('2026-10'),
      ],
    );
    await _show(tester, backend);

    expect(find.text('octobre 2026'), findsOneWidget);
    expect(find.text('décembre 2026'), findsNothing);
  });

  testWidgets('un appui ouvre le PDF par son adresse signée', (tester) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')]);
    await _show(tester, backend);

    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    expect(backend.requestedPaths, ['$_careRecipientId/2026-11.pdf']);
    expect(backend.openedUrls, [
      'https://signed.example.test/$_careRecipientId/2026-11.pdf?token=abc',
    ]);
  });

  testWidgets('deux appuis rapides ne lancent qu\'une ouverture', (
    tester,
  ) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')])
      ..urlGate = Completer<void>();
    await _show(tester, backend);

    await tester.tap(_openButton);
    await tester.pump();
    await tester.tap(_openButton, warnIfMissed: false);
    await tester.pump();
    backend.urlGate!.complete();
    await tester.pumpAndSettle();

    expect(backend.requestedPaths, hasLength(1));
    expect(backend.openedUrls, hasLength(1));
  });

  testWidgets('sans carnet, une phrase dit qu\'il arrivera en fin de mois', (
    tester,
  ) async {
    await _show(tester, _FakeBackend());

    expect(
      find.text('Votre premier carnet arrivera au début du mois prochain.'),
      findsOneWidget,
    );
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets(
    'une liste en échec est dite au vouvoiement, sans le texte du package',
    (tester) async {
      final backend = _FakeBackend(
        listFailure: const AppError(AppErrorCode.validation, _packageMessage),
      );
      await _show(tester, backend);

      expect(
        find.text(
          "Votre carnet n'est pas disponible pour le moment. "
          'Réessayez dans un instant.',
        ),
        findsOneWidget,
      );
      expect(find.text(_packageMessage), findsNothing);
      expect(find.textContaining('Choisis'), findsNothing);

      // Le réessai relit la liste et affiche le carnet.
      backend
        ..listFailure = null
        ..recaps = [_recap('2026-11')];
      await tester.tap(find.widgetWithText(FilledButton, 'Réessayer'));
      await tester.pumpAndSettle();

      expect(backend.listCalls, 2);
      expect(_openButton, findsOneWidget);
      expect(find.text('Réessayer'), findsNothing);
    },
  );

  testWidgets('une adresse refusée est dite au vouvoiement', (tester) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')])
      ..urlFailure = const AppError(AppErrorCode.forbidden, _packageUrlMessage);
    await _show(tester, backend);

    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    expect(find.text(_openFailed), findsOneWidget);
    expect(find.text(_packageUrlMessage), findsNothing);
    expect(backend.openedUrls, isEmpty);
    // Le bouton reste là : un nouvel appui est possible.
    expect(_openButton, findsOneWidget);
  });

  testWidgets('un téléphone qui ne sait pas afficher le PDF est expliqué', (
    tester,
  ) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')])..canOpen = false;
    await _show(tester, backend);

    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    expect(find.text(_openFailed), findsOneWidget);
  });

  testWidgets('un appui réussi efface l\'erreur précédente', (tester) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')])..canOpen = false;
    await _show(tester, backend);
    await tester.tap(_openButton);
    await tester.pumpAndSettle();
    expect(find.text(_openFailed), findsOneWidget);

    backend.canOpen = true;
    await tester.tap(_openButton);
    await tester.pumpAndSettle();

    expect(find.text(_openFailed), findsNothing);
  });

  testWidgets('aucune génération ni administration n\'est proposée', (
    tester,
  ) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')]);
    await _show(tester, backend);

    expect(find.textContaining('énérer'), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.byType(MonthlyRecapsSection), findsNothing);
    // Un seul bouton : l'ouverture du carnet.
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('pendant le chargement, un indicateur est annoncé', (
    tester,
  ) async {
    final gate = Completer<Result<List<MonthlyRecap>>>();
    final backend = _FakeBackend();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSimoneTheme(taille: SimoneTaille.senior),
        home: Scaffold(
          body: LatestMonthlyRecapCard(
            careRecipientId: _careRecipientId,
            listMonthlyRecaps: ({required String careRecipientId}) =>
                gate.future,
            getRecapDownloadUrl: backend.url,
            openUrl: backend.open,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Chargement de votre carnet'), findsOneWidget);
    gate.complete(const Result.ok([]));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('le bouton est grand et les textes font 18 points au moins', (
    tester,
  ) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')]);
    await _show(tester, backend);

    final size = tester.getSize(_openButton);
    expect(size.height, greaterThanOrEqualTo(64));
    expect(size.width, greaterThanOrEqualTo(280));

    for (final label in ['Votre carnet du mois', 'novembre 2026']) {
      final style = tester.widget<Text>(find.text(label)).style!;
      expect(style.fontSize, greaterThanOrEqualTo(18), reason: label);
    }
    final context = tester.element(find.text('Ouvrir mon carnet'));
    final labelStyle = DefaultTextStyle.of(context).style;
    expect(labelStyle.fontSize, greaterThanOrEqualTo(18));
  });

  testWidgets("une réponse tardive de l'ancienne personne est ignorée", (
    tester,
  ) async {
    final late = Completer<Result<List<MonthlyRecap>>>();
    final backend = _FakeBackend(
      recaps: [_recap('2026-11', careRecipientId: 'proche-2')],
    );
    Future<Result<List<MonthlyRecap>>> list({required String careRecipientId}) {
      if (careRecipientId == _careRecipientId) return late.future;
      return backend.list(careRecipientId: careRecipientId);
    }

    Widget card(String id) => MaterialApp(
      home: Scaffold(
        body: LatestMonthlyRecapCard(
          careRecipientId: id,
          listMonthlyRecaps: list,
          getRecapDownloadUrl: backend.url,
          openUrl: backend.open,
        ),
      ),
    );

    await tester.pumpWidget(card(_careRecipientId));
    await tester.pumpWidget(card('proche-2'));
    await tester.pumpAndSettle();
    expect(find.text('novembre 2026'), findsOneWidget);

    late.complete(Result.ok([_recap('2026-12')]));
    await tester.pumpAndSettle();

    expect(find.text('novembre 2026'), findsOneWidget);
    expect(find.text('décembre 2026'), findsNothing);
  });

  testWidgets('une autre personne liée recharge le carnet', (tester) async {
    final backend = _FakeBackend(recaps: [_recap('2026-11')]);
    await _show(tester, backend);
    await _show(tester, backend, careRecipientId: 'proche-2');

    expect(backend.listedIds, [_careRecipientId, 'proche-2']);
  });
}
