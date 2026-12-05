import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/registration_repository.dart';

class SupabaseRegistrationRepository implements RegistrationRepository {
  SupabaseRegistrationRepository(this._client);

  final SupabaseClient _client;

  /// La RLS `registrations_insert` exige `registered_by` = le profil connecté
  /// et que ce profil soit dans le cercle du proche. Le statut prend sa valeur
  /// par défaut, `proposee` : on ne l'envoie pas, pour ne jamais rien imposer.
  @override
  Future<Result<void>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  }) async {
    final profileId = _client.auth.currentUser?.id;
    if (profileId == null) return const Result.err(_notSignedIn);
    try {
      await _client.from('registrations').insert({
        'activity_id': activityId,
        'care_recipient_id': careRecipientId,
        'registered_by': profileId,
      });
      return const Result.ok(null);
    } catch (error) {
      return Result.err(proposeErrorFrom(error));
    }
  }
}

const _notSignedIn =
    AppError(AppErrorCode.unauthenticated, "Tu n'es plus connecté. Reconnecte-toi puis réessaie.");

/// Traduit l'échec d'un insert dans `registrations` en phrase pour l'utilisateur.
/// `23505` : la contrainte `unique (activity_id, care_recipient_id)`.
/// `42501` : la RLS refuse, le profil n'est pas dans le cercle de ce proche.
AppError proposeErrorFrom(Object error) {
  if (error is PostgrestException) {
    switch (error.code) {
      case '23505':
        return alreadyProposedError;
      case '42501':
        return const AppError(
          AppErrorCode.forbidden,
          "Tu ne peux pas proposer d'activité à ce proche : tu n'es pas dans son cercle.",
        );
    }
  }
  return const AppError(AppErrorCode.unexpected, "La proposition n'a pas pu partir. Réessaie.");
}
