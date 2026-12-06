import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/elder_account_repository.dart';

const _unexpected = AppError(AppErrorCode.unexpected, "Le compte Aîné n'a pas pu être créé. Réessaie.");

/// Phrase par défaut de chaque code du contrat, quand la fonction n'en donne pas.
const _defaults = {
  400: AppError(AppErrorCode.validation, "Vérifie l'adresse e-mail et le mot de passe."),
  401: AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.'),
  403: AppError(AppErrorCode.forbidden, "Seul l'aidant principal peut créer le compte Aîné."),
  409: AppError(AppErrorCode.conflict, 'Ce proche a déjà un compte Aîné, ou cet e-mail est déjà pris.'),
};

/// Création par l'Edge Function `create-elder-account`, avec le jeton de l'utilisateur.
/// La fonction vérifie elle-même que l'appelant est l'aidant principal du cercle.
class SupabaseElderAccountRepository implements ElderAccountRepository {
  SupabaseElderAccountRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<String>> createElderAccount(
      {required String careRecipientId, required String email, required String password}) async {
    try {
      final response = await _client.functions.invoke('create-elder-account',
          body: {'care_recipient_id': careRecipientId, 'email': email, 'password': password});
      return elderAccountResult(status: response.status, body: response.data);
    } on FunctionException catch (e) {
      // Le relais de Supabase répond aussi par une FunctionException, avec un message
      // technique, parfois en anglais : seule la fonction parle à l'utilisateur.
      return elderAccountResult(status: e.status, body: e is FunctionsHttpException ? e.details : null);
    } catch (_) {
      // Ni l'exception ni le corps envoyé ne partent dans un message : le mot de passe y est.
      return const Result.err(_unexpected);
    }
  }
}

/// Lit la réponse de `create-elder-account` : `201 { account_id }`, ou
/// `400`, `401`, `403`, `409` avec `{ message }`. Le message de la fonction n'est
/// montré que pour ces codes : une erreur 500 peut porter une trace.
Result<String> elderAccountResult({required int status, Object? body}) {
  if (status >= 200 && status < 300) {
    final id = body is Map ? body['account_id'] : null;
    return id is String && id.isNotEmpty ? Result.ok(id) : const Result.err(_unexpected);
  }
  final fallback = _defaults[status];
  if (fallback == null) return const Result.err(_unexpected);
  final message = body is Map ? body['message'] : null;
  return Result.err(
    message is String && message.trim().isNotEmpty ? AppError(fallback.code, message.trim()) : fallback,
  );
}
