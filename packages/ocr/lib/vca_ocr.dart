/// API publique de la lecture de document (OCR) (#181, WEB-08).
library;

export 'src/composition.dart' show OcrUseCases, composeOcr;
export 'src/data/repositories/supabase_ocr_token_provider.dart'
    show OcrTokenProvider;
export 'src/domain/entities/ocr_document.dart';
export 'src/domain/repositories/ocr_repository.dart';
export 'src/domain/usecases/extract_text_from_image.dart'
    show ExtractTextFromImage, maxOcrUploadBytes;
export 'src/presentation/ocr_controller.dart';
export 'src/presentation/ocr_scan_dialog.dart';
