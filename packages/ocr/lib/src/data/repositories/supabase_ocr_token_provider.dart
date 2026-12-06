import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

/// Fournit un jeton court terme pour authentifier un appel OCR.
typedef OcrTokenProvider = Future<Result<String>> Function();

/// Abstraction d'appel d'une Edge Function pour tester sans réseau.
typedef OcrFunctionInvoker = Future<Object?> Function(
  String name,
  Map<String, dynamic> body,
);

const _unauthenticated = AppError(
  AppErrorCode.unauthenticated,
  'Reconnecte-toi pour lire un document.',
);
const _unexpected = AppError(
  AppErrorCode.unexpected,
  "Impossible d'autoriser la lecture du document. Réessaie.",
);

/// Demande un jeton court terme à l'Edge Function `media-token` (scope `ocr`).
class SupabaseOcrTokenProvider {
  SupabaseOcrTokenProvider(SupabaseClient client)
      : _invoke = ((name, body) async {
          final response = await client.functions.invoke(name, body: body);
          return response.data;
        });

  SupabaseOcrTokenProvider.custom(this._invoke);

  final OcrFunctionInvoker _invoke;

  Future<Result<String>> fetchToken() async {
    try {
      final data = await _invoke('media-token', {'scope': 'ocr'});
      return ocrTokenFromResponse(data);
    } on FunctionException catch (e) {
      return Result.err(e.status == 401 ? _unauthenticated : _unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }
}

/// Extrait et valide le jeton court terme renvoyé par `media-token`.
Result<String> ocrTokenFromResponse(Object? data) {
  if (data is! Map) return const Result.err(_unexpected);
  final token = data['token'];
  if (token is! String || token.trim().isEmpty) {
    return const Result.err(_unexpected);
  }
  return Result.ok(token.trim());
}
