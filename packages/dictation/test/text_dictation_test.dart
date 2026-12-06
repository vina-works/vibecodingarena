import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeRecorder implements AudioRecorder {
  Result<void> startResult = const Result.ok(null);
  int starts = 0;
  int stops = 0;
  StreamController<Uint8List>? _audioController;

  @override
  Stream<Uint8List> get audio =>
      _audioController?.stream ?? const Stream.empty();

  @override
  Future<Result<void>> start() async {
    starts++;
    if (startResult is Ok<void>) {
      _audioController = StreamController<Uint8List>.broadcast();
    }
    return startResult;
  }

  @override
  Future<void> stop() async {
    stops++;
    await _audioController?.close();
    _audioController = null;
  }
}

class _FakeTranscriber implements Transcriber {
  Completer<Result<String>>? pending;
  Result<String> nextResult = const Result.ok('Atelier peinture ce matin.');
  void Function(String text)? onPartialCallback;
  DictationCancellation? lastCancellation;
  bool throwIfCancelled = false;

  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async {
    onPartialCallback = onPartial;
    lastCancellation = cancellation;
    if (pending != null) {
      return pending!.future;
    }
    await audio.drain<void>();
    if (throwIfCancelled && (cancellation?.isCancelled ?? false)) {
      return const Result.err(
        AppError(AppErrorCode.unexpected, 'Annulé.'),
      );
    }
    return nextResult;
  }
}

const _deniedError = AppError(AppErrorCode.forbidden, 'Micro refusé.');
const _busyError = AppError(
  AppErrorCode.unexpected,
  'Le serveur de dictée est occupé. Réessaie dans un instant.',
);

void main() {
  group('makeTranscribeText', () {
    test('retourne le texte nettoyé sans extraction', () async {
      final transcriber = _FakeTranscriber()
        ..nextResult = const Result.ok('  Promenade dans le jardin.  ');
      final useCase = makeTranscribeText(transcriber: transcriber);

      final res = await useCase(audio: const Stream.empty());
      expect(res.when(ok: (v) => v, err: (_) => null), 'Promenade dans le jardin.');
    });

    test('refuse un texte vide ou trop long et remonte une erreur', () async {
      final emptyTranscriber = _FakeTranscriber()
        ..nextResult = const Result.ok('   ');
      final emptyRes = await makeTranscribeText(transcriber: emptyTranscriber)(
        audio: const Stream.empty(),
      );
      expect(
        emptyRes.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation,
      );

      final longTranscriber = _FakeTranscriber()
        ..nextResult = Result.ok('a' * 4001);
      final longRes = await makeTranscribeText(transcriber: longTranscriber)(
        audio: const Stream.empty(),
      );
      expect(
        longRes.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation,
      );

      final failingTranscriber = _FakeTranscriber()
        ..nextResult = const Result.err(_busyError);
      final failRes = await makeTranscribeText(transcriber: failingTranscriber)(
        audio: const Stream.empty(),
      );
      expect(
        failRes.when(ok: (_) => null, err: (e) => e.message),
        _busyError.message,
      );
    });

    test('refuse si déjà annulé avant de lancer la transcription', () async {
      final cancellation = DictationCancellation()..cancel();
      final transcriber = _FakeTranscriber();
      final res = await makeTranscribeText(transcriber: transcriber)(
        audio: const Stream.empty(),
        cancellation: cancellation,
      );
      expect(res.isOk, isFalse);
      expect(transcriber.lastCancellation, isNull);
    });
  });

  group('TextDictationController', () {
    test('reçoit des partiels en direct puis retourne le texte final au stop',
        () async {
      final recorder = _FakeRecorder();
      final transcriber = _FakeTranscriber()..pending = Completer<Result<String>>();
      final ctrl = TextDictationController(
        recorder: recorder,
        transcribe: makeTranscribeText(transcriber: transcriber),
      );
      addTearDown(ctrl.dispose);

      expect(ctrl.status, TextDictationStatus.idle);
      await ctrl.start();
      expect(ctrl.status, TextDictationStatus.recording);
      expect(ctrl.isRecording, isTrue);

      transcriber.onPartialCallback?.call('Atelier');
      expect(ctrl.liveTranscript, 'Atelier');

      transcriber.onPartialCallback?.call('Atelier jardinage');
      expect(ctrl.liveTranscript, 'Atelier jardinage');

      final stopFuture = ctrl.stop();
      expect(ctrl.status, TextDictationStatus.finishing);
      expect(recorder.stops, 1);

      transcriber.pending!.complete(
        const Result.ok('Atelier jardinage très apprécié.'),
      );
      final text = await stopFuture;

      expect(text, 'Atelier jardinage très apprécié.');
      expect(ctrl.status, TextDictationStatus.idle);
      expect(ctrl.liveTranscript, '');
      expect(ctrl.error, isNull);
    });

    test('passe en erreur si le micro est refusé', () async {
      final recorder = _FakeRecorder()..startResult = const Result.err(_deniedError);
      final ctrl = TextDictationController(
        recorder: recorder,
        transcribe: makeTranscribeText(transcriber: _FakeTranscriber()),
      );
      addTearDown(ctrl.dispose);

      await ctrl.start();
      expect(ctrl.status, TextDictationStatus.failed);
      expect(ctrl.error?.message, _deniedError.message);
    });

    test('ferme le micro si le serveur échoue pendant la dictée', () async {
      final recorder = _FakeRecorder();
      final transcriber = _FakeTranscriber()..pending = Completer<Result<String>>();
      final ctrl = TextDictationController(
        recorder: recorder,
        transcribe: makeTranscribeText(transcriber: transcriber),
      );
      addTearDown(ctrl.dispose);

      await ctrl.start();
      transcriber.pending!.complete(const Result.err(_busyError));
      await Future<void>.delayed(Duration.zero);

      expect(ctrl.status, TextDictationStatus.failed);
      expect(ctrl.error?.message, _busyError.message);
      expect(recorder.stops, 1);
    });

    test('cancel annule la session, ferme le micro et repasse en idle', () async {
      final recorder = _FakeRecorder();
      final transcriber = _FakeTranscriber()..pending = Completer<Result<String>>();
      final ctrl = TextDictationController(
        recorder: recorder,
        transcribe: makeTranscribeText(transcriber: transcriber),
      );
      addTearDown(ctrl.dispose);

      await ctrl.start();
      transcriber.onPartialCallback?.call('Texte partiel');
      await ctrl.cancel();

      expect(transcriber.lastCancellation?.isCancelled, isTrue);
      expect(recorder.stops, 1);
      expect(ctrl.status, TextDictationStatus.idle);
      expect(ctrl.liveTranscript, '');
      expect(ctrl.error, isNull);
    });

    test('dispose pendant la dictée annule et ferme le micro', () async {
      final recorder = _FakeRecorder();
      final transcriber = _FakeTranscriber()..pending = Completer<Result<String>>();
      final ctrl = TextDictationController(
        recorder: recorder,
        transcribe: makeTranscribeText(transcriber: transcriber),
      );

      await ctrl.start();
      ctrl.dispose();

      expect(transcriber.lastCancellation?.isCancelled, isTrue);
      expect(recorder.stops, 1);
    });
  });

  group('TextDictationBar', () {
    testWidgets('affiche les partiels puis insère le texte final après un texte existant',
        (tester) async {
      final recorder = _FakeRecorder();
      final transcriber = _FakeTranscriber()..pending = Completer<Result<String>>();
      final ctrl = TextDictationController(
        recorder: recorder,
        transcribe: makeTranscribeText(transcriber: transcriber),
      );
      addTearDown(ctrl.dispose);
      final targetCtrl = TextEditingController(text: 'Ce matin,');
      addTearDown(targetCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TextDictationBar(
              controller: ctrl,
              targetController: targetCtrl,
            ),
          ),
        ),
      );

      expect(find.text('Dicter'), findsOneWidget);
      await tester.tap(find.text('Dicter'));
      await tester.pump();

      expect(find.text('Arrêter la dictée'), findsOneWidget);
      expect(find.text('Annuler'), findsOneWidget);
      expect(find.text('Écoute en cours...'), findsOneWidget);

      transcriber.onPartialCallback?.call('Robert a chanté');
      await tester.pump();
      expect(find.text('Robert a chanté'), findsOneWidget);

      await tester.tap(find.text('Arrêter la dictée'));
      await tester.pump();
      transcriber.pending!.complete(const Result.ok('Robert a chanté avec le groupe.'));
      await tester.pumpAndSettle();

      expect(targetCtrl.text, 'Ce matin, Robert a chanté avec le groupe.');
      expect(find.text('Dicter'), findsOneWidget);
    });

    testWidgets('affiche le message d erreur en français sans effacer le champ',
        (tester) async {
      final recorder = _FakeRecorder()..startResult = const Result.err(_deniedError);
      final ctrl = TextDictationController(
        recorder: recorder,
        transcribe: makeTranscribeText(transcriber: _FakeTranscriber()),
      );
      addTearDown(ctrl.dispose);
      final targetCtrl = TextEditingController(text: 'Note déjà saisie');
      addTearDown(targetCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TextDictationBar(
              controller: ctrl,
              targetController: targetCtrl,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Dicter'));
      await tester.pumpAndSettle();

      expect(find.text(_deniedError.message), findsOneWidget);
      expect(targetCtrl.text, 'Note déjà saisie');
    });
  });
}
