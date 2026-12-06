import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/domain/entities/proposals.dart';
import 'package:vca_dictation/src/domain/repositories/audio_recorder.dart';
import 'package:vca_dictation/src/domain/repositories/item_extractor.dart';
import 'package:vca_dictation/src/domain/repositories/transcriber.dart';
import 'package:vca_dictation/src/domain/usecases/dictate_and_extract.dart';
import 'package:vca_dictation/src/presentation/dictation_controller.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeRecorder implements AudioRecorder {
  Result<void> startResult = const Result.ok(null);
  int starts = 0;
  int stops = 0;
  final _audioController = StreamController<Uint8List>.broadcast();

  @override
  Stream<Uint8List> get audio => _audioController.stream;

  @override
  Future<Result<void>> start() async {
    starts++;
    return startResult;
  }

  @override
  Future<void> stop() async {
    stops++;
    await _audioController.close();
  }
}

class _FakeDictateSession {
  final completer = Completer<Result<Dictation>>();
  void Function(String partial)? onPartial;
  Stream<Uint8List>? receivedAudio;
  DictationCancellation? cancellation;

  Future<Result<Dictation>> call({
    required String careRecipientId,
    required Stream<Uint8List> audio,
    void Function(String partial)? onPartial,
    DictationCancellation? cancellation,
  }) {
    receivedAudio = audio;
    this.onPartial = onPartial;
    this.cancellation = cancellation;
    return completer.future;
  }
}

class _PendingTranscriber implements Transcriber {
  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async {
    await audio.drain<void>();
    return const Result.ok('Dentiste demain');
  }
}

class _RecordingExtractor implements ItemExtractor {
  final calls = <(String, String)>[];

  @override
  Future<Result<Proposals>> extract({
    required String careRecipientId,
    required String text,
  }) async {
    calls.add((careRecipientId, text));
    return const Result.ok(_proposals);
  }
}

const _proposals = Proposals(tasks: [], expenses: []);
const _dictation = Dictation(text: 'Dentiste demain', proposals: _proposals);
const _busyError = AppError(AppErrorCode.unexpected, 'Serveur occupé.');
const _deniedError = AppError(AppErrorCode.forbidden, 'Micro refusé.');

void main() {
  test(
    'partiels reçus mettent à jour liveTranscript avec notification',
    () async {
      final recorder = _FakeRecorder();
      final session = _FakeDictateSession();
      final controller = DictationController(
        careRecipientId: 'proche-1',
        recorder: recorder,
        dictateAndExtract: session.call,
      );

      expect(controller.liveTranscript, '');
      final notifications = <String>[];
      controller.addListener(
        () => notifications.add(controller.liveTranscript),
      );

      await controller.start();
      expect(controller.step, DictationStep.recording);

      session.onPartial?.call('Dentiste');
      expect(controller.liveTranscript, 'Dentiste');

      session.onPartial?.call('Dentiste demain');
      expect(controller.liveTranscript, 'Dentiste demain');
      expect(notifications, contains('Dentiste'));
      expect(notifications, contains('Dentiste demain'));
    },
  );

  test('stop ferme le micro, attend le résultat et passe à done', () async {
    final recorder = _FakeRecorder();
    final session = _FakeDictateSession();
    final controller = DictationController(
      careRecipientId: 'proche-1',
      recorder: recorder,
      dictateAndExtract: session.call,
    );

    await controller.start();
    final stopFuture = controller.stop();
    expect(controller.step, DictationStep.processing);
    expect(recorder.stops, 1);

    session.completer.complete(const Result.ok(_dictation));
    await stopFuture;

    expect(controller.step, DictationStep.done);
    expect(controller.dictation?.text, 'Dentiste demain');
  });

  test(
    'erreur busy pendant enregistrement passe le contrôleur à failed',
    () async {
      final recorder = _FakeRecorder();
      final session = _FakeDictateSession();
      final controller = DictationController(
        careRecipientId: 'proche-1',
        recorder: recorder,
        dictateAndExtract: session.call,
      );

      await controller.start();
      expect(controller.step, DictationStep.recording);

      session.completer.complete(const Result.err(_busyError));
      await pumpEventQueue();

      expect(controller.step, DictationStep.failed);
      expect(controller.error?.message, 'Serveur occupé.');
    },
  );

  test(
    'permission micro refusée passe à failed sans lancer la dictée',
    () async {
      final recorder = _FakeRecorder()
        ..startResult = const Result.err(_deniedError);
      final session = _FakeDictateSession();
      final controller = DictationController(
        careRecipientId: 'proche-1',
        recorder: recorder,
        dictateAndExtract: session.call,
      );

      await controller.start();

      expect(controller.step, DictationStep.failed);
      expect(controller.error?.code, AppErrorCode.forbidden);
      expect(session.receivedAudio, isNull);
    },
  );

  test('quitter en pleine dictée (dispose) ferme le micro', () async {
    final recorder = _FakeRecorder();
    final session = _FakeDictateSession();
    final controller = DictationController(
      careRecipientId: 'proche-1',
      recorder: recorder,
      dictateAndExtract: session.call,
    );

    await controller.start();
    expect(controller.step, DictationStep.recording);

    controller.dispose();
    expect(recorder.stops, 1);
  });

  test(
    'quitter en pleine dictée (dispose) ferme le micro et n appelle jamais l extraction',
    () async {
      final recorder = _FakeRecorder();
      final extractor = _RecordingExtractor();
      final dictate = makeDictateAndExtract(
        transcriber: _PendingTranscriber(),
        extractor: extractor,
      );
      final controller = DictationController(
        careRecipientId: 'proche-1',
        recorder: recorder,
        dictateAndExtract: dictate,
      );

      await controller.start();
      expect(controller.step, DictationStep.recording);

      controller.dispose();
      expect(recorder.stops, 1);

      await pumpEventQueue();
      expect(extractor.calls, isEmpty);
    },
  );
}
