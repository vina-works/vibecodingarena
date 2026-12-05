import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/activity.dart';
import '../../domain/repositories/activity_repository.dart';

class SupabaseActivityRepository implements ActivityRepository {
  SupabaseActivityRepository(this._client);

  final SupabaseClient _client;

  /// Toute personne connectée lit les activités (RLS `activities_select_authenticated`).
  @override
  Future<Result<List<Activity>>> listUpcomingActivities({required DateTime from}) async {
    try {
      final rows = await _client
          .from('activities')
          .select('id, title, theme, starts_at, location, capacity')
          .gte('starts_at', from.toUtc().toIso8601String())
          .order('starts_at', ascending: true);
      return Result.ok([for (final row in rows) activityFromRow(row)]);
    } catch (_) {
      return const Result.err(
        AppError(AppErrorCode.unexpected, "Les activités n'ont pas pu se charger. Réessaie."),
      );
    }
  }

  /// Même lecture que les activités à venir, avec les photos.
  @override
  Future<Result<List<Activity>>> listPastActivities({required DateTime before}) async {
    try {
      final rows = await _client
          .from('activities')
          .select('id, title, theme, starts_at, location, capacity, photos')
          .lt('starts_at', before.toUtc().toIso8601String())
          .order('starts_at', ascending: false);
      return Result.ok([for (final row in rows) activityFromRow(row)]);
    } catch (_) {
      return const Result.err(
        AppError(AppErrorCode.unexpected, "Les activités passées n'ont pas pu se charger. Réessaie."),
      );
    }
  }
}

/// Transforme une ligne de `public.activities` en [Activity]. Lève une erreur
/// sur une ligne illisible : le repository la change en [AppError].
/// Une ligne lue sans la colonne `photos` donne une liste vide.
Activity activityFromRow(Map<String, dynamic> row) => Activity(
      id: row['id'] as String,
      title: row['title'] as String,
      theme: row['theme'] as String,
      startsAt: DateTime.parse(row['starts_at'] as String),
      location: row['location'] as String,
      capacity: row['capacity'] as int,
      photos: [for (final photo in (row['photos'] as List?) ?? const []) photo as String],
    );
