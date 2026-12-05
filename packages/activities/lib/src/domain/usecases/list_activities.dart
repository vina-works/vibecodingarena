import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';
import '../repositories/activity_repository.dart';

typedef ListActivities = Future<Result<List<Activity>>> Function();

/// Les activités à venir, la plus proche en premier : celles qui ne sont pas
/// terminées, y compris celles en cours (voir [Activity.isOverAt]).
///
/// La requête filtre déjà les activités passées ; on refait le filtre et le tri
/// ici pour que la règle ne dépende pas de la data. [now] est injectable pour
/// que les tests figent l'heure.
ListActivities makeListActivities({
  required ActivityRepository repository,
  DateTime Function() now = DateTime.now,
}) =>
    () async {
      final from = now();
      final res = await repository.listUpcomingActivities(from: from);
      return res.when(
        ok: (activities) {
          final upcoming = [
            for (final a in activities)
              if (!a.isOverAt(from)) a,
          ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
          return Result.ok(upcoming);
        },
        err: Result.err,
      );
    };

/// Garde les activités dont le titre ou le thème contient [word], sans tenir
/// compte des majuscules ni des accents. Un mot vide garde tout.
List<Activity> filterByWord(List<Activity> activities, String word) {
  final needle = normalizeForSearch(word.trim());
  if (needle.isEmpty) return activities;
  return [
    for (final a in activities)
      if (normalizeForSearch(a.title).contains(needle) ||
          normalizeForSearch(a.theme).contains(needle))
        a,
  ];
}
