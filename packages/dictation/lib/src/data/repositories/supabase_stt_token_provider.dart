import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

/// Fournit un jeton court terme pour authentifier une session STT streaming.
typedef SttTokenProvider = Future<Result<String>> Function();

/// Abstraction d'appel d'une Edge Function pour tester sans réseau.
typedef SttFunctionInvoker = Future<Object?> Function(
  String name,
  Map<String, dynamic> body,
);

const _unauthenticated = AppError(
  AppErrorCode.unauthenticated,
  'Reconnecte-toi pour utiliser la dictée.',
);
const _unexpected = AppError(
  AppErrorCode.unexpected,
  "Impossible d'autoriser la dictée. Réessaie.",
);

/// Demande un jeton court terme à l'Edge Function `media-token` (scope `stt`).
class SupabaseSttTokenProvider {
  SupabaseSttTokenProvider(SupabaseClient client)
      : _invoke = ((name, body) async {
          final response = await client.functions.invoke(name, body: body);
          return response.data;
        });

  SupabaseSttTokenProvider.custom(this._invoke);

  final SttFunctionInvoker _invoke;

  Future<Result<String>> fetchToken() async {
    try {
      final data = await _invoke('media-token', {'scope': 'stt'});
      return sttTokenFromResponse(data);
    } on FunctionException catch (e) {
      return Result.err(e.status == 401 ? _unauthenticated : _unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }
}

/// Extrait et valide le jeton court terme renvoyé par `media-token`.
Result<String> sttTokenFromResponse(Object? data) {
  if (data is! Map) return const Result.err(_unexpected);
  final token = data['token'];
  if (token is! String || token.trim().isEmpty) {
    return const Result.err(_unexpected);
  }
  return Result.ok(token.trim());
}
