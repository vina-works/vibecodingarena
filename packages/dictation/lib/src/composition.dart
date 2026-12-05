import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import 'data/repositories/supabase_item_extractor.dart';
import 'domain/repositories/audio_recorder.dart';
import 'domain/repositories/transcriber.dart';
import 'domain/usecases/dictate_and_extract.dart';
import 'presentation/dictation_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
class DictationFeature {
  DictationFeature(this.client);

  final SupabaseClient client;

  late final DictateAndExtract dictateAndExtract = makeDictateAndExtract(
    transcriber: const _UnavailableTranscriber(),
    extractor: SupabaseItemExtractor(client),
  );

  /// Écran « Ajout par dictée » pour la personne aidée [careRecipientId].
  Widget page({required String careRecipientId}) => DictationPage(
        careRecipientId: careRecipientId,
        recorder: const _UnavailableRecorder(),
        dictateAndExtract: dictateAndExtract,
      );
}

const _unavailable =
    AppError(AppErrorCode.unexpected, "La dictée n'est pas encore disponible sur ce téléphone.");

/// En attendant la transcription sur le téléphone (PR 4 du plan de FAM-09),
/// la dictée répond par une phrase plutôt que de planter.
class _UnavailableTranscriber implements Transcriber {
  const _UnavailableTranscriber();

  @override
  Future<Result<String>> transcribe({required String audioPath}) async =>
      const Result.err(_unavailable);
}

/// Même attente pour le micro (PR 4 du plan de FAM-09).
class _UnavailableRecorder implements AudioRecorder {
  const _UnavailableRecorder();

  @override
  Future<Result<void>> start() async => const Result.err(_unavailable);

  @override
  Future<Result<String>> stop() async => const Result.err(_unavailable);
}
