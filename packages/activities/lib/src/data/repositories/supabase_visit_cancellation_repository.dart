import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/visit_cancellation_repository.dart';

class SupabaseVisitCancellationRepository
    implements VisitCancellationRepository {
  SupabaseVisitCancellationRepository(this._client);

  final SupabaseClient _client;

  /// Seule la fonction SQL `cancel_visit` annule une visite : elle vérifie que
  /// l'appelant est le compte lié à la fiche et écrit qui et quand.
  @override
  Future<Result<void>> cancelVisit({required String registrationId}) async {
    try {
      await _client.rpc(
        'cancel_visit',
        params: {'p_registration_id': registrationId},
      );
      return const Result.ok(null);
    } catch (error) {
      return Result.err(cancelVisitErrorFrom(error));
    }
  }
}

const _signedOut = AppError(
  AppErrorCode.unauthenticated,
  'Votre session a pris fin. Reconnectez-vous puis réessayez.',
);

/// Codes d'un jeton refusé : le statut HTTP 401, ou ceux de PostgREST (JWT
/// absent, invalide ou expiré).
const _expiredSessionCodes = {'401', 'PGRST301', 'PGRST302', 'PGRST303'};

/// Traduit l'échec de `cancel_visit` en phrase pour la personne aidée.
/// `22023` et `P0002` : une règle de la fonction, dont le message est déjà une
/// phrase au vouvoiement. `42501` : la fonction refuse faute d'accès actif
/// (« Votre accès est suspendu. », sa phrase est rendue telle quelle), ou
/// PostgREST refuse l'appel faute de session : alors seule une reconnexion
/// aide, et le message technique du serveur n'est jamais montré.
AppError cancelVisitErrorFrom(Object error) {
  if (error is PostgrestException) {
    switch (error.code) {
      case '22023':
        return AppError(AppErrorCode.validation, error.message);
      case 'P0002':
        return AppError(AppErrorCode.notFound, error.message);
      case '42501':
        if (error.message.startsWith('permission denied')) return _signedOut;
        return AppError(AppErrorCode.forbidden, error.message);
      default:
        if (_expiredSessionCodes.contains(error.code)) return _signedOut;
    }
  }
  return const AppError(
    AppErrorCode.unexpected,
    "L'annulation n'a pas pu se faire. Réessayez.",
  );
}
