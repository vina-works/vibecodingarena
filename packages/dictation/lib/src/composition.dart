import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/vca_tasks.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'data/repositories/pcm_audio_recorder.dart';
import 'data/repositories/supabase_item_extractor.dart';
import 'data/repositories/supabase_stt_token_provider.dart';
import 'data/repositories/ws_transcriber.dart';
import 'domain/entities/proposals.dart';
import 'domain/repositories/audio_recorder.dart';
import 'domain/repositories/item_extractor.dart';
import 'domain/repositories/task_adder.dart';
import 'domain/repositories/transcriber.dart';
import 'domain/usecases/add_proposals.dart';
import 'domain/usecases/dictate_and_extract.dart';
import 'domain/usecases/extract_proposals_from_text.dart';
import 'domain/usecases/transcribe_text.dart';
import 'presentation/dictation_page.dart';
import 'presentation/document_scan_page.dart';
import 'presentation/text_dictation_controller.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
///
/// [createTask] vient de la feature tasks : les propositions retenues passent
/// par le même ajout qu'une tâche saisie à la main.
///
/// [recorder], [transcriber] et [extractor] remplacent le micro, la
/// transcription et l'extraction, pour que les tests de bout en bout simulent
/// une dictée. Sans eux, l'app garde son câblage habituel.
///
/// [ocrController] et [pickDocument] activent l'écran « Lire un document » ;
/// sans eux, l'option reste absente de l'app.
class DictationFeature {
  DictationFeature(this.client,
      {required this.createTask,
      AudioRecorder? recorder,
      Transcriber? transcriber,
      ItemExtractor? extractor,
      this.ocrController,
      this.pickDocument})
      : _recorder = recorder ?? _defaultRecorder(),
        _transcriber = transcriber ?? _defaultTranscriber(client),
        _extractor = extractor ?? SupabaseItemExtractor(client);

  final SupabaseClient client;
  final CreateTask createTask;
  final AudioRecorder _recorder;
  final Transcriber _transcriber;
  final ItemExtractor _extractor;
  final OcrController? ocrController;
  final PickDocumentImage? pickDocument;

  late final DictateAndExtract dictateAndExtract =
      makeDictateAndExtract(transcriber: _transcriber, extractor: _extractor);

  late final AddProposals addProposals =
      makeAddProposals(adder: _CreateTaskAdder(createTask));

  late final ExtractProposalsFromText extractProposalsFromText =
      makeExtractProposalsFromText(extractor: _extractor);

  bool get canScanDocument => ocrController != null && pickDocument != null;

  /// Écran « Lire un document » pour la personne aidée [careRecipientId].
  /// Null quand la lecture OCR n'est pas configurée : l'app cache l'option.
  Widget? documentPage({required String careRecipientId}) {
    if (ocrController == null || pickDocument == null) return null;
    return DocumentScanPage(
      careRecipientId: careRecipientId,
      ocrController: ocrController!,
      pickDocument: pickDocument!,
      extractProposals: extractProposalsFromText,
      addProposals: addProposals,
    );
  }

  /// Écran « Ajout par dictée » pour la personne aidée [careRecipientId].
  Widget page({required String careRecipientId}) => DictationPage(
        careRecipientId: careRecipientId,
        recorder: _recorder,
        dictateAndExtract: dictateAndExtract,
        addProposals: addProposals,
      );
}

/// Compose un contrôleur de dictée texte en streaming (sans extraction),
/// sécurisé par le jeton court terme `media-token`.
TextDictationController composeTextDictation(
  SupabaseClient client, {
  AudioRecorder? recorder,
  Transcriber? transcriber,
}) =>
    TextDictationController(
      recorder: recorder ?? _defaultRecorder(),
      transcribe: makeTranscribeText(
        transcriber: transcriber ?? _defaultTranscriber(client),
      ),
    );

AudioRecorder _defaultRecorder() => sttEnabled(
      configured: Env.isSttConfigured,
    )
        ? PcmAudioRecorder()
        : const _UnavailableRecorder();

Transcriber _defaultTranscriber(SupabaseClient client) {
  if (!sttEnabled(configured: Env.isSttConfigured)) {
    return const _UnavailableTranscriber();
  }
  final uri = sttStreamUri(Env.sttApiUrl);
  final tokenProvider = SupabaseSttTokenProvider(client);
  return WsTranscriber(
    connect: () => _connectWebSocket(uri),
    getToken: tokenProvider.fetchToken,
  );
}

Future<Result<TranscriptionChannel>> _connectWebSocket(Uri uri) async {
  try {
    final channel = WebSocketChannel.connect(uri);
    await channel.ready;
    return Result.ok(WebSocketTranscriptionChannel(channel));
  } catch (_) {
    return const Result.err(AppError(
      AppErrorCode.unexpected,
      "Impossible de joindre le serveur de dictée. Réessaie.",
    ));
  }
}

/// Branche l'ajout des propositions sur `CreateTask` de la feature tasks.
class _CreateTaskAdder implements TaskAdder {
  const _CreateTaskAdder(this.createTask);

  final CreateTask createTask;

  @override
  Future<Result<void>> addTask({required String careRecipientId, required String title,
      required ProposedTaskType type, DateTime? dueAt, String note = '', double? amount}) async {
    final created = await createTask(careRecipientId: careRecipientId, title: title,
        type: _taskType(type), dueAt: dueAt, note: note, amount: amount);
    return switch (created) {
      Ok() => const Result.ok(null),
      Err(:final error) => Result.err(error),
    };
  }

  static TaskType _taskType(ProposedTaskType type) => switch (type) {
        ProposedTaskType.rdv => TaskType.rdv,
        ProposedTaskType.course => TaskType.course,
        ProposedTaskType.depense => TaskType.depense,
        ProposedTaskType.accompagnement => TaskType.accompagnement,
      };
}

const _unavailable =
    AppError(AppErrorCode.unexpected, "La dictée n'est pas encore disponible sur ce téléphone.");

/// Quand le serveur STT n'est pas configuré, la dictée répond par une phrase
/// plutôt que de planter.
class _UnavailableTranscriber implements Transcriber {
  const _UnavailableTranscriber();

  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async =>
      const Result.err(_unavailable);
}

/// Même attente pour le micro quand STT n'est pas configuré.
class _UnavailableRecorder implements AudioRecorder {
  const _UnavailableRecorder();

  @override
  Future<Result<void>> start() async => const Result.err(_unavailable);

  @override
  Stream<Uint8List> get audio => const Stream.empty();

  @override
  Future<void> stop() async {}
}
