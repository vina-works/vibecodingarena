import 'package:vca_shared/vca_shared.dart';

import '../entities/ocr_document.dart';

/// Contrat d'extraction de texte depuis une image.
abstract interface class OcrRepository {
  Future<Result<OcrResult>> extractText(OcrImageInput input);
}
