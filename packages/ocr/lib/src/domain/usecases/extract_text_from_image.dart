import 'package:vca_shared/vca_shared.dart';

import '../entities/ocr_document.dart';
import '../repositories/ocr_repository.dart';

/// Taille maximale acceptée par la passerelle OCR (20 Mio).
const int maxOcrUploadBytes = 20 * 1024 * 1024;

typedef ExtractTextFromImage = Future<Result<OcrResult>> Function(
  OcrImageInput input,
);

/// Valide l'image avant l'appel au service OCR.
ExtractTextFromImage makeExtractTextFromImage({
  required OcrRepository repository,
}) {
  return (OcrImageInput input) async {
    final cleanName = input.fileName.trim();
    if (cleanName.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le nom du fichier image est manquant.',
        ),
      );
    }
    if (input.bytes.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "Choisis une image non vide avant de lancer la lecture.",
        ),
      );
    }
    if (input.bytes.length > maxOcrUploadBytes) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          "L'image dépasse la limite de 20 Mio.",
        ),
      );
    }

    return repository.extractText(
      OcrImageInput(
        bytes: input.bytes,
        fileName: cleanName,
        contentType: input.contentType,
      ),
    );
  };
}
