import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/circle_invitation_repository.dart';

const _sendFailed = AppError(AppErrorCode.unexpected, "L'invitation n'a pas pu être envoyée. Réessaie.");

/// Phrase par défaut de chaque code du contrat, quand la fonction n'en donne pas.
const _defaults = {
  400: AppError(AppErrorCode.validation, "Vérifie l'adresse e-mail."),
  401: AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.'),
  403: AppError(AppErrorCode.forbidden, 'Seul un membre du cercle peut inviter un proche.'),
  409: AppError(AppErrorCode.conflict, 'Cette personne fait déjà partie du cercle.'),
};

/// Envoi par l'Edge Function `invite-circle-member`, acceptation par la fonction
/// SQL `accept_circle_invitation`, toutes deux avec le jeton de l'utilisateur.
class SupabaseCircleInvitationRepository implements CircleInvitationRepository {
  SupabaseCircleInvitationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<void>> inviteToCircle({required String careRecipientId, required String email}) async {
    try {
      final response = await _client.functions
          .invoke('invite-circle-member', body: {'care_recipient_id': careRecipientId, 'email': email});
      return invitationSentResult(status: response.status, body: response.data);
    } on FunctionException catch (e) {
      return invitationSentResult(status: e.status, body: e.details);
    } catch (_) {
      return const Result.err(_sendFailed);
    }
  }

  @override
  Future<Result<String>> acceptCircleInvitation(String token) async {
    try {
      final id = await _client.rpc<dynamic>('accept_circle_invitation', params: {'invitation_token': token});
      return id is String ? Result.ok(id) : Result.err(acceptanceError(null));
    } on PostgrestException catch (e) {
      return Result.err(acceptanceError(e.code));
    } catch (_) {
      return Result.err(acceptanceError(null));
    }
  }
}

/// Lit la réponse de `invite-circle-member`. Le message de la fonction n'est
/// montré que pour les codes du contrat : une erreur 500 peut porter une trace.
Result<void> invitationSentResult({required int status, Object? body}) {
  if (status >= 200 && status < 300) return const Result.ok(null);
  final fallback = _defaults[status];
  if (fallback == null) return const Result.err(_sendFailed);
  final message = body is Map ? body['message'] : null;
  return Result.err(
    message is String && message.trim().isNotEmpty ? AppError(fallback.code, message.trim()) : fallback,
  );
}

/// Traduit le code d'erreur de `accept_circle_invitation` en phrase.
AppError acceptanceError(String? code) => switch (code) {
      'P0002' => const AppError(AppErrorCode.notFound, 'Cette invitation a déjà servi ou a été remplacée.'),
      'P0001' => const AppError(AppErrorCode.validation, 'Cette invitation a expiré. Demande une nouvelle invitation.'),
      '42501' => const AppError(
          AppErrorCode.forbidden, "Cette invitation est pour une autre adresse. Connecte-toi avec l'adresse invitée."),
      _ => const AppError(AppErrorCode.unexpected, "L'invitation n'a pas pu être acceptée. Réessaie."),
    };
