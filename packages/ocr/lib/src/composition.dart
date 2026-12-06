import 'package:http/http.dart' as http;

import 'data/repositories/http_ocr_repository.dart';
import 'domain/repositories/ocr_repository.dart';
import 'domain/usecases/extract_text_from_image.dart';

/// Seul fichier de la feature qui connaît les use cases ET la data.
class OcrUseCases {
  const OcrUseCases({required this.extractText});

  final ExtractTextFromImage extractText;

  factory OcrUseCases.fromRepository(OcrRepository repository) => OcrUseCases(
        extractText: makeExtractTextFromImage(repository: repository),
      );
}

OcrUseCases composeOcr({
  required String baseUrl,
  required String apiKey,
  http.Client? client,
}) {
  final repo = HttpOcrRepository(
    baseUrl: baseUrl,
    apiKey: apiKey,
    client: client,
  );
  return OcrUseCases.fromRepository(repo);
}
