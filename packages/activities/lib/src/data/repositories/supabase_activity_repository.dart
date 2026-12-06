import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/activity.dart';
import '../../domain/repositories/activity_repository.dart';

class SupabaseActivityRepository implements ActivityRepository {
  SupabaseActivityRepository(this._client);

  final SupabaseClient _client;

  /// Toute personne connectée lit les activités (RLS `activities_select_authenticated`)
  /// et les structures (`organizations_select_authenticated`), dont l'adresse sert
  /// aux suggestions.
  @override
  Future<Result<List<Activity>>> listUpcomingActivities({required DateTime from}) async {
    try {
      final rows = await _client
          .from('activities')
          .select(upcomingColumns)
          .eq('type', ordinaryActivityType)
          .or(upcomingFilter(from))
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
          .select('id, title, theme, starts_at, ends_at, location, capacity, photos')
          .eq('type', ordinaryActivityType)
          .or(pastFilter(before))
          .order('starts_at', ascending: false);
      return Result.ok([for (final row in rows) activityFromRow(row)]);
    } catch (_) {
      return const Result.err(
        AppError(AppErrorCode.unexpected, "Les activités passées n'ont pas pu se charger. Réessaie."),
      );
    }
  }
}

/// Le type des activités des listes. Une visite (#36) n'y figure pas : elle n'a ni
/// lieu ni structure obligatoires, et se lit dans l'agenda de la personne aidée.
const ordinaryActivityType = 'activite';

/// Colonnes des activités à venir, avec l'adresse de la structure jointe : sans
/// elle, le critère « adresse de la structure » des suggestions ne trouve rien.
const upcomingColumns = 'id, title, theme, starts_at, ends_at, location, capacity, organizations(address)';

/// Pas encore terminée à [now] : même règle que [Activity.isOverAt], le début
/// faisant foi quand la fin manque.
String upcomingFilter(DateTime now) {
  final at = now.toUtc().toIso8601String();
  return 'ends_at.gte.$at,and(ends_at.is.null,starts_at.gte.$at)';
}

/// L'inverse exact de [upcomingFilter] : aucune activité dans les deux listes ni dans aucune.
String pastFilter(DateTime now) {
  final at = now.toUtc().toIso8601String();
  return 'ends_at.lt.$at,and(ends_at.is.null,starts_at.lt.$at)';
}

/// Transforme une ligne de `public.activities` en [Activity]. Lève une erreur
/// sur une ligne illisible : le repository la change en [AppError].
/// Une ligne lue sans la colonne `photos` donne une liste vide, sans la
/// structure jointe une adresse null.
Activity activityFromRow(Map<String, dynamic> row) => Activity(
      organizationAddress: switch (row['organizations']) {
        {'address': final String address} => address,
        _ => null,
      },
      id: row['id'] as String,
      title: row['title'] as String,
      theme: row['theme'] as String,
      startsAt: DateTime.parse(row['starts_at'] as String),
      endsAt: switch (row['ends_at']) { final String endsAt => DateTime.parse(endsAt), _ => null },
      location: row['location'] as String,
      capacity: row['capacity'] as int?,
      photos: [for (final photo in (row['photos'] as List?) ?? const []) photo as String],
    );
