import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/http_ocr_repository.dart';
import 'data/repositories/supabase_ocr_token_provider.dart';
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
  required SupabaseClient supabaseClient,
  OcrTokenProvider? tokenProvider,
  http.Client? client,
}) {
  final getToken =
      tokenProvider ?? SupabaseOcrTokenProvider(supabaseClient).fetchToken;
  final repo = HttpOcrRepository(
    baseUrl: baseUrl,
    getToken: getToken,
    client: client,
  );
  return OcrUseCases.fromRepository(repo);
}
