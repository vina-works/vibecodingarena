import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/activity_proposal.dart';
import '../../domain/entities/registration_record.dart';
import '../../domain/repositories/proposal_repository.dart';

const _select =
    'id, status, care_recipient_id, created_at, activities(title, type, starts_at, ends_at, location)';

// !inner : une inscription dont l'activité est exclue par les filtres de
// `pendingProposal` disparaît du résultat, au lieu de revenir sans activité.
const _pendingSelect =
    'id, status, care_recipient_id, created_at, activities!inner(title, type, starts_at, ends_at, location)';

const _loadFallback = AppError(
  AppErrorCode.unexpected,
  "Votre proposition n'a pas pu se charger. Réessayez.",
);

const _answerFallback = AppError(
  AppErrorCode.unexpected,
  "Votre réponse n'a pas pu être enregistrée. Réessayez.",
);

class SupabaseProposalRepository implements ProposalRepository {
  SupabaseProposalRepository(this._client, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final SupabaseClient _client;
  final DateTime Function() _now;

  @override
  Future<Result<ActivityProposal?>> pendingProposal({
    required String careRecipientId,
  }) => _guard(_loadFallback, () async {
    // PostgREST ne trie pas les inscriptions par un champ de la table
    // embarquée : on filtre côté serveur (à venir, non annulée), puis on trie
    // ici. Un cercle a peu de propositions en attente à la fois.
    final rows = await _client
        .from('registrations')
        .select(_pendingSelect)
        .eq('care_recipient_id', careRecipientId)
        .eq('status', 'proposee')
        .isFilter('activities.cancelled_at', null)
        .gte('activities.ends_at', _now().toUtc().toIso8601String());
    final proposals = rows.map(_mapProposal).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return proposals.isEmpty ? null : proposals.first;
  });

  @override
  Future<Result<ActivityProposal>> answerProposal({
    required String registrationId,
    required bool accepted,
  }) => _guard(_answerFallback, () async {
    // Pas de maybeSingle ici : sur un PATCH sans ligne, PostgREST répond 406
    // (PGRST116) au lieu d'une liste vide. Une liste vide est le cas normal
    // d'une proposition déjà répondue.
    final updated = await _client
        .from('registrations')
        .update({'status': accepted ? 'acceptee' : 'refusee'})
        .eq('id', registrationId)
        .eq('status', 'proposee')
        .select(_select);
    if (updated.isNotEmpty) {
      return _mapProposal(updated.first);
    }
    final current = await _client
        .from('registrations')
        .select(_select)
        .eq('id', registrationId)
        .maybeSingle();
    if (current != null) {
      return _mapProposal(current);
    }
    throw const _ProposalGone();
  });

  ActivityProposal _mapProposal(Map<String, dynamic> row) {
    final activity = row['activities'] is Map<String, dynamic>
        ? row['activities'] as Map<String, dynamic>
        : null;

    final createdAtRaw = row['created_at'] as String?;
    final fallbackDate = createdAtRaw != null
        ? DateTime.parse(createdAtRaw).toLocal()
        : DateTime.now().toLocal();

    final startsAtRaw = activity?['starts_at'] as String?;
    final endsAtRaw = activity?['ends_at'] as String?;

    final startsAt = startsAtRaw != null
        ? DateTime.parse(startsAtRaw).toLocal()
        : fallbackDate;
    final endsAt = endsAtRaw != null
        ? DateTime.parse(endsAtRaw).toLocal()
        : fallbackDate;

    return ActivityProposal(
      registrationId: row['id'] as String,
      activityTitle: (activity?['title'] as String?) ?? 'Activité',
      startsAt: startsAt,
      endsAt: endsAt,
      location: (activity?['location'] as String?) ?? '',
      status: RegistrationStatus.fromName(row['status'] as String?),
      isVisit: activity?['type'] == 'visite',
    );
  }

  Future<Result<T>> _guard<T>(
    AppError fallback,
    Future<T> Function() action,
  ) async {
    if (_client.auth.currentUser == null) {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          'Connectez-vous pour voir votre proposition.',
        ),
      );
    }
    try {
      return Result.ok(await action());
    } on _ProposalGone {
      return const Result.err(
        AppError(AppErrorCode.notFound, "Cette proposition n'existe plus."),
      );
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        return const Result.err(
          AppError(
            AppErrorCode.forbidden,
            'Vous ne pouvez plus répondre à cette proposition.',
          ),
        );
      }
      return Result.err(fallback);
    } catch (_) {
      return Result.err(fallback);
    }
  }
}

class _ProposalGone implements Exception {
  const _ProposalGone();
}
