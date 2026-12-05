import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import 'data/repositories/supabase_item_extractor.dart';
import 'domain/repositories/transcriber.dart';
import 'domain/usecases/dictate_and_extract.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'écran de dictée viendra s'y brancher (PR 5 du plan de FAM-09).
class DictationFeature {
  DictationFeature(this.client);

  final SupabaseClient client;

  late final DictateAndExtract dictateAndExtract = makeDictateAndExtract(
    transcriber: const _UnavailableTranscriber(),
    extractor: SupabaseItemExtractor(client),
  );
}

/// En attendant la transcription sur le téléphone (PR 4 du plan de FAM-09),
/// la dictée répond par une phrase plutôt que de planter.
class _UnavailableTranscriber implements Transcriber {
  const _UnavailableTranscriber();

  @override
  Future<Result<String>> transcribe({required String audioPath}) async => const Result.err(
      AppError(AppErrorCode.unexpected, "La dictée n'est pas encore disponible sur ce téléphone."));
}
