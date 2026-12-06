/// API publique de la feature dictation. Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart' show DictationFeature;
export 'src/domain/entities/proposals.dart'
    show Proposals, ProposedExpense, ProposedTask, ProposedTaskType;
export 'src/domain/repositories/audio_recorder.dart' show AudioRecorder;
export 'src/domain/repositories/item_extractor.dart' show ItemExtractor;
export 'src/domain/repositories/transcriber.dart'
    show DictationCancellation, Transcriber;
export 'src/domain/usecases/extract_proposals_from_text.dart'
    show ExtractProposalsFromText, makeExtractProposalsFromText;
export 'src/presentation/document_scan_page.dart'
    show DocumentImageSource, DocumentScanPage, PickDocumentImage;
