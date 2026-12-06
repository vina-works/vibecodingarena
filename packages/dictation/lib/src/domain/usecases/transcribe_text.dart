import 'dart:typed_data';

import 'package:vca_shared/vca_shared.dart';

import '../repositories/transcriber.dart';
import 'dictate_and_extract.dart';

typedef TranscribeText = Future<Result<String>> Function({
  required Stream<Uint8List> audio,
  void Function(String partial)? onPartial,
  DictationCancellation? cancellation,
});

/// Transcrit une dictée vocale en texte simple en streaming, sans extraction
/// de tâches ni écriture en base.
TranscribeText makeTranscribeText({required Transcriber transcriber}) => ({
      required Stream<Uint8List> audio,
      void Function(String partial)? onPartial,
      DictationCancellation? cancellation,
    }) async {
      if (cancellation?.isCancelled ?? false) {
        return const Result.err(
          AppError(AppErrorCode.unexpected, 'Dictée interrompue.'),
        );
      }
      final transcribed = await transcriber.transcribeStream(
        audio: audio,
        onPartial: onPartial,
        cancellation: cancellation,
      );
      if (cancellation?.isCancelled ?? false) {
        return const Result.err(
          AppError(AppErrorCode.unexpected, 'Dictée interrompue.'),
        );
      }
      final String text;
      switch (transcribed) {
        case Err(:final error):
          return Result.err(error);
        case Ok(:final value):
          text = value.trim();
      }
      if (text.isEmpty) return const Result.err(emptyDictationError);
      if (text.length > maxDictationLength) {
        return const Result.err(dictationTooLongError);
      }
      return Result.ok(text);
    };
