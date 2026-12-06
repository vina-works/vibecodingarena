import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/vca_tasks.dart';

// Les faux n'importent que l'API publique : c'est ce qu'écrira une app ou un
// test de bout en bout pour simuler une dictée.

class _FakeRecorder implements AudioRecorder {
  final _audioController = StreamController<Uint8List>.broadcast();

  @override
  Stream<Uint8List> get audio => _audioController.stream;

  @override
  Future<Result<void>> start() async => const Result.ok(null);

  @override
  Future<void> stop() async {
    await _audioController.close();
  }
}

class _FakeTranscriber implements Transcriber {
  int calls = 0;

  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async {
    calls++;
    onPartial?.call('Dentiste mardi');
    return const Result.ok('Dentiste mardi et taxi 23 euros');
  }
}

class _FakeExtractor implements ItemExtractor {
  final calls = <(String, String)>[];

  @override
  Future<Result<Proposals>> extract({
    required String careRecipientId,
    required String text,
  }) async {
    calls.add((careRecipientId, text));
    return const Result.ok(
      Proposals(
        tasks: [ProposedTask(title: 'Dentiste', type: ProposedTaskType.rdv)],
        expenses: [ProposedExpense(title: 'Taxi', amount: 23)],
      ),
    );
  }
}

class _FakeOcrRepo implements OcrRepository {
  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async =>
      const Result.ok(OcrResult(text: ''));
}

// Le client n'appelle jamais le réseau ici : l'extraction est remplacée, ou
// la dictée s'arrête au micro. Sans rafraîchissement automatique, aucun minuteur
// ne survit au test.
SupabaseClient _client() => SupabaseClient(
  'https://example.test',
  'cle-publishable-de-test',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

CreateTask _createTask(SupabaseClient client) =>
    TasksFeature(client).createTask;

const _unavailable = "La dictée n'est pas encore disponible sur ce téléphone.";

Future<void> _startDictation(
  WidgetTester tester,
  DictationFeature feature,
) async {
  await tester.pumpWidget(
    MaterialApp(home: feature.page(careRecipientId: 'proche-1')),
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Dicter'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'un micro, une transcription et une extraction injectés font une dictée',
    (tester) async {
      final client = _client();
      final transcriber = _FakeTranscriber();
      final extractor = _FakeExtractor();
      final feature = DictationFeature(
        client,
        createTask: _createTask(client),
        recorder: _FakeRecorder(),
        transcriber: transcriber,
        extractor: extractor,
      );

      await _startDictation(tester, feature);
      expect(find.text(_unavailable), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Arrêter'));
      await tester.pumpAndSettle();

      expect(transcriber.calls, 1);
      expect(extractor.calls, [
        ('proche-1', 'Dentiste mardi et taxi 23 euros'),
      ]);
      expect(find.text('Ton message'), findsOneWidget);
      expect(find.text('Dentiste mardi et taxi 23 euros'), findsOneWidget);
      expect(find.text('Dentiste'), findsOneWidget);
      expect(find.text('Taxi'), findsOneWidget);
    },
  );

  testWidgets("sans rien d'injecté, la dictée n'est toujours pas disponible", (
    tester,
  ) async {
    final client = _client();
    final feature = DictationFeature(client, createTask: _createTask(client));

    await _startDictation(tester, feature);

    expect(find.text(_unavailable), findsOneWidget);
  });

  test(
    "sans ocrController ni pickDocument, canScanDocument est faux et documentPage rend null",
    () {
      final client = _client();
      final feature = DictationFeature(client, createTask: _createTask(client));

      expect(feature.canScanDocument, isFalse);
      expect(feature.documentPage(careRecipientId: 'proche-1'), isNull);
    },
  );

  test(
    "avec ocrController et un picker, canScanDocument est vrai et documentPage rend un DocumentScanPage",
    () {
      final client = _client();
      final repo = _FakeOcrRepo();
      final ctrl = OcrController(OcrUseCases.fromRepository(repo));
      final feature = DictationFeature(
        client,
        createTask: _createTask(client),
        ocrController: ctrl,
        pickDocument: (source) async => null,
      );

      expect(feature.canScanDocument, isTrue);
      expect(
        feature.documentPage(careRecipientId: 'proche-1'),
        isA<DocumentScanPage>(),
      );
    },
  );
}
