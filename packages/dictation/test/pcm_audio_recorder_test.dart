import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/data/repositories/pcm_audio_recorder.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeMicrophoneCapture implements MicrophoneCapture {
  bool permission = true;
  bool throwOnPermission = false;
  bool throwOnStart = false;
  final streamController = StreamController<Uint8List>();
  bool stopped = false;

  @override
  Future<bool> hasPermission() async {
    if (throwOnPermission) throw Exception('Plugin error');
    return permission;
  }

  @override
  Future<Stream<Uint8List>> startStream() async {
    if (throwOnStart) throw Exception('Plugin error');
    return streamController.stream;
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  void dispose() {
    streamController.close();
  }
}

void main() {
  test(
    'refus de permission renvoie une erreur forbidden en français',
    () async {
      final capture = _FakeMicrophoneCapture()..permission = false;
      addTearDown(capture.dispose);
      final recorder = PcmAudioRecorder(capture: capture);

      final result = await recorder.start();

      expect(result, isA<Err<void>>());
      final error = (result as Err<void>).error;
      expect(error.code, AppErrorCode.forbidden);
      expect(error.message, contains('micro'));
    },
  );

  test('échec du plugin traduit en AppError sans exception', () async {
    final capture = _FakeMicrophoneCapture()..throwOnStart = true;
    addTearDown(capture.dispose);
    final recorder = PcmAudioRecorder(capture: capture);

    final result = await recorder.start();

    expect(result, isA<Err<void>>());
    final error = (result as Err<void>).error;
    expect(error.code, AppErrorCode.unexpected);
    expect(error.message, contains('micro'));
  });

  test('start puis stop émettent les données et ferment le flux', () async {
    final capture = _FakeMicrophoneCapture();
    addTearDown(capture.dispose);
    final recorder = PcmAudioRecorder(capture: capture);

    final started = await recorder.start();
    expect(started, isA<Ok<void>>());

    final received = <Uint8List>[];
    final done = Completer<void>();
    recorder.audio.listen(received.add, onDone: done.complete);

    final chunk = Uint8List.fromList([1, 2, 3, 4]);
    capture.streamController.add(chunk);
    await pumpEventQueue();

    expect(received, [chunk]);

    await recorder.stop();
    await done.future;

    expect(capture.stopped, isTrue);
  });
}
