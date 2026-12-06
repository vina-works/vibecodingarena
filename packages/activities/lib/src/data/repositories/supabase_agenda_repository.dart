import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/agenda_entry.dart';
import '../../domain/repositories/agenda_repository.dart';

// !inner : une inscription dont l'activité est exclue par les filtres disparaît
// du résultat, au lieu de revenir sans activité.
const _select =
    'id, activities!inner(title, starts_at, ends_at, location, type)';

const _fallback = AppError(
  AppErrorCode.unexpected,
  "Votre agenda n'a pas pu se charger. Réessayez.",
);

class SupabaseAgendaRepository implements AgendaRepository {
  SupabaseAgendaRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<List<AgendaEntry>>> acceptedEntries({
    required String careRecipientId,
    DateTime? endsAfter,
    DateTime? startsBefore,
  }) async {
    if (_client.auth.currentUser == null) {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          'Connectez-vous pour voir votre agenda.',
        ),
      );
    }
    try {
      // Pas de filtre sur `type` : l'agenda mêle activités et visites. Le tri
      // se fait ici, PostgREST ne trie pas par un champ de la table embarquée.
      var query = _client
          .from('registrations')
          .select(_select)
          .eq('care_recipient_id', careRecipientId)
          .eq('status', 'acceptee')
          .isFilter('activities.cancelled_at', null);
      if (endsAfter != null) {
        query = query.gte(
          'activities.ends_at',
          endsAfter.toUtc().toIso8601String(),
        );
      }
      if (startsBefore != null) {
        query = query.lt(
          'activities.starts_at',
          startsBefore.toUtc().toIso8601String(),
        );
      }
      final rows = await query;
      final entries = rows.map(_map).toList()
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      return Result.ok(entries);
    } catch (_) {
      return const Result.err(_fallback);
    }
  }

  AgendaEntry _map(Map<String, dynamic> row) {
    final activity = row['activities'] as Map<String, dynamic>;
    final location = (activity['location'] as String?)?.trim();
    return AgendaEntry(
      registrationId: row['id'] as String,
      title: activity['title'] as String,
      startsAt: DateTime.parse(activity['starts_at'] as String).toLocal(),
      endsAt: DateTime.parse(activity['ends_at'] as String).toLocal(),
      location: location == null || location.isEmpty ? null : location,
      isVisit: activity['type'] == 'visite',
    );
  }
}
