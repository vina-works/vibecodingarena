import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/visit_repository.dart';

class SupabaseVisitRepository implements VisitRepository {
  SupabaseVisitRepository(this._client);

  final SupabaseClient _client;

  /// Seule la fonction SQL `propose_visit` écrit une visite : l'API n'a aucun
  /// droit d'insertion direct dessus. Le droit d'agir vient du profil connecté.
  @override
  Future<Result<void>> proposeVisit({
    required String careRecipientId,
    required DateTime startsAt,
    required DateTime endsAt,
    required String message,
    required String? location,
  }) async {
    try {
      await _client.rpc(
        'propose_visit',
        params: {
          'p_care_recipient_id': careRecipientId,
          'p_starts_at': startsAt.toUtc().toIso8601String(),
          'p_ends_at': endsAt.toUtc().toIso8601String(),
          'p_description': message,
          'p_location': location,
        },
      );
      return const Result.ok(null);
    } catch (error) {
      return Result.err(proposeVisitErrorFrom(error));
    }
  }
}

/// Traduit l'échec de `propose_visit` en phrase pour l'utilisateur.
/// `42501` : le profil n'est ni dans le cercle ni dans la structure du proche.
/// `22023` : une règle de la fonction, dont le message est déjà une phrase.
AppError proposeVisitErrorFrom(Object error) {
  if (error is PostgrestException) {
    switch (error.code) {
      case '42501':
        return const AppError(
          AppErrorCode.forbidden,
          "Tu ne peux pas proposer de visite à ce proche : tu n'es pas dans son cercle.",
        );
      case '22023':
        return AppError(AppErrorCode.validation, error.message);
    }
  }
  return const AppError(
    AppErrorCode.unexpected,
    "La proposition n'a pas pu partir. Réessaie.",
  );
}
