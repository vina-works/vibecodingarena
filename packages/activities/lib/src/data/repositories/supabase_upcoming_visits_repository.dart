import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/upcoming_visit.dart';
import '../../domain/repositories/upcoming_visits_repository.dart';

// !inner : une inscription dont l'activité est écartée par les filtres
// disparaît du résultat, au lieu de revenir sans activité.
const _select = 'id, activities!inner(title, starts_at, ends_at, location)';

/// La carte montre les prochaines visites, pas un agenda : trois suffisent.
const _maxVisits = 3;

const _loadFallback = AppError(
  AppErrorCode.unexpected,
  "Vos visites n'ont pas pu se charger. Réessayez.",
);

class SupabaseUpcomingVisitsRepository implements UpcomingVisitsRepository {
  SupabaseUpcomingVisitsRepository(this._client, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final SupabaseClient _client;
  final DateTime Function() _now;

  @override
  Future<Result<List<UpcomingVisit>>> upcomingVisits({
    required String careRecipientId,
  }) async {
    if (_client.auth.currentUser == null) {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          'Connectez-vous pour voir vos visites.',
        ),
      );
    }
    try {
      // PostgREST ne trie pas par un champ de la table embarquée : on filtre côté
      // serveur, puis on trie ici. Une personne aidée a peu de visites à venir.
      final rows = await _client
          .from('registrations')
          .select(_select)
          .eq('care_recipient_id', careRecipientId)
          .eq('status', 'acceptee')
          .eq('activities.type', 'visite')
          .isFilter('activities.cancelled_at', null)
          .gte('activities.ends_at', _now().toUtc().toIso8601String());
      final visits = rows.map(_map).toList()
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      return Result.ok(visits.take(_maxVisits).toList());
    } catch (_) {
      return const Result.err(_loadFallback);
    }
  }

  UpcomingVisit _map(Map<String, dynamic> row) {
    final activity = row['activities'] as Map<String, dynamic>;
    return UpcomingVisit(
      registrationId: row['id'] as String,
      title: activity['title'] as String,
      startsAt: DateTime.parse(activity['starts_at'] as String).toLocal(),
      endsAt: DateTime.parse(activity['ends_at'] as String).toLocal(),
      // Nul pour une visite de la famille : ni structure, ni lieu.
      location: (activity['location'] as String?) ?? '',
    );
  }
}
