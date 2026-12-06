import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/pending_visit.dart';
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

  @override
  Future<Result<List<PendingVisit>>> listMyPendingVisits({
    required String careRecipientId,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          "Tu n'es plus connecté. Reconnecte-toi puis réessaie.",
        ),
      );
    }
    try {
      final rows = await _client
          .from('registrations')
          .select('activities!inner(id, starts_at, ends_at, location)')
          .eq('care_recipient_id', careRecipientId)
          .eq('registered_by', userId)
          .eq('status', 'proposee')
          .eq('activities.type', 'visite')
          .isFilter('activities.cancelled_at', null)
          .gte('activities.ends_at', DateTime.now().toUtc().toIso8601String());
      return Result.ok([
        for (final row in rows)
          if (row['activities'] is Map<String, dynamic>)
            PendingVisit(
              activityId: (row['activities'] as Map)['id'] as String,
              startsAt: DateTime.parse(
                (row['activities'] as Map)['starts_at'] as String,
              ).toLocal(),
              endsAt: DateTime.parse(
                (row['activities'] as Map)['ends_at'] as String,
              ).toLocal(),
              location: ((row['activities'] as Map)['location'] as String?) ?? '',
            ),
      ]);
    } catch (_) {
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          "Tes visites proposées n'ont pas pu se charger. Réessaie.",
        ),
      );
    }
  }

  /// Seule la fonction SQL `withdraw_visit` retire une visite : elle vérifie
  /// que l'appelant en est l'auteur et que la personne aidée n'a pas répondu.
  @override
  Future<Result<void>> withdrawVisit({required String activityId}) async {
    try {
      await _client.rpc('withdraw_visit', params: {'p_activity_id': activityId});
      return const Result.ok(null);
    } catch (error) {
      return Result.err(withdrawVisitErrorFrom(error));
    }
  }
}

/// Traduit l'échec de `propose_visit` en phrase pour l'utilisateur.
/// `42501` : la fonction refuse. Sans session, la phrase de la base le dit ;
/// sinon le profil n'est ni dans le cercle ni dans la structure du proche.
/// `22023` : une règle de la fonction, dont le message est déjà une phrase.
/// `P0001` : l'accès du cercle est suspendu (#260), message déjà une phrase.
AppError proposeVisitErrorFrom(Object error) {
  if (error is PostgrestException) {
    switch (error.code) {
      case '42501':
        if (error.message == _notSignedInMessage) {
          return const AppError(
            AppErrorCode.unauthenticated,
            "Tu n'es plus connecté. Reconnecte-toi puis réessaie.",
          );
        }
        return const AppError(
          AppErrorCode.forbidden,
          "Tu ne peux pas proposer de visite à ce proche : tu n'es pas dans son cercle.",
        );
      case '22023':
        return AppError(AppErrorCode.validation, error.message);
      case 'P0001':
        return AppError(AppErrorCode.forbidden, error.message);
    }
  }
  return const AppError(
    AppErrorCode.unexpected,
    "La proposition n'a pas pu partir. Réessaie.",
  );
}

/// La phrase que `propose_visit` lève quand aucun compte n'est connecté.
const _notSignedInMessage = 'Connecte-toi pour proposer une visite.';

/// Traduit l'échec de `withdraw_visit`. `P0002` et `22023` : une règle de la
/// fonction, dont le message est déjà une phrase au tutoiement.
AppError withdrawVisitErrorFrom(Object error) {
  if (error is PostgrestException) {
    switch (error.code) {
      case 'P0002':
        return AppError(AppErrorCode.notFound, error.message);
      case '22023':
        return AppError(AppErrorCode.validation, error.message);
      case '42501':
        return const AppError(
          AppErrorCode.unauthenticated,
          "Tu n'es plus connecté. Reconnecte-toi puis réessaie.",
        );
    }
  }
  return const AppError(
    AppErrorCode.unexpected,
    "La visite n'a pas pu être retirée. Réessaie.",
  );
}
