import 'dart:typed_data';

import 'package:vca_shared/vca_shared.dart';

import '../entities/proposals.dart';
import '../repositories/item_extractor.dart';
import '../repositories/transcriber.dart';

/// Longueur maximale du texte envoyé, la même borne que l'Edge Function `extract-items`.
const maxDictationLength = 4000;

const noCareRecipientToDictateError = AppError(
  AppErrorCode.validation,
  'Choisis la personne aidée avant de dicter.',
);
const emptyDictationError = AppError(
  AppErrorCode.validation,
  "Je n'ai rien entendu. Réessaie en parlant près du téléphone.",
);
const dictationTooLongError = AppError(
  AppErrorCode.validation,
  'Ta dictée est trop longue. Coupe-la en plusieurs messages plus courts.',
);

typedef DictateAndExtract =
    Future<Result<Dictation>> Function({
      required String careRecipientId,
      required Stream<Uint8List> audio,
      void Function(String partial)? onPartial,
      DictationCancellation? cancellation,
    });

/// « Dicter puis extraire » : transcrit l'enregistrement en streaming, puis
/// envoie le texte seul à l'extraction. Les propositions ne sont pas enregistrées.
DictateAndExtract makeDictateAndExtract({
  required Transcriber transcriber,
  required ItemExtractor extractor,
}) =>
    ({
      required String careRecipientId,
      required Stream<Uint8List> audio,
      void Function(String partial)? onPartial,
      DictationCancellation? cancellation,
    }) async {
      if (careRecipientId.trim().isEmpty) {
        return const Result.err(noCareRecipientToDictateError);
      }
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
      // Si l'aidant a abandonné la dictée pendant la transcription, ne pas extraire.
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
      final extracted = await extractor.extract(
        careRecipientId: careRecipientId,
        text: text,
      );
      return switch (extracted) {
        Err(:final error) => Result.err(error),
        Ok(:final value) => Result.ok(Dictation(text: text, proposals: value)),
      };
    };
