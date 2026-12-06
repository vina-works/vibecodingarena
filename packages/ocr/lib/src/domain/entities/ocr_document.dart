/// Image transmise au service de lecture optique (OCR).
class OcrImageInput {
  const OcrImageInput({
    required this.bytes,
    required this.fileName,
    required this.contentType,
  });

  final List<int> bytes;
  final String fileName;
  final String contentType;
}

/// Texte brut extrait d'une image par OCR.
class OcrResult {
  const OcrResult({required this.text});

  final String text;
}
