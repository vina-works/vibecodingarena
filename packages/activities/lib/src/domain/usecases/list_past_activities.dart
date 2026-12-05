import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';
import '../repositories/activity_repository.dart';

typedef ListPastActivities = Future<Result<List<Activity>>> Function();

/// Les activités passées, la plus récente en premier, pour retrouver leurs photos.
///
/// Une activité est passée une fois terminée (voir [Activity.isOverAt]) : c'est le contraire exact de
/// `makeListActivities`, pour qu'aucune activité ne manque ni n'apparaisse deux fois.
/// Comme pour les activités à venir, on refait le filtre et le tri ici, et [now]
/// est injectable pour que les tests figent l'heure.
ListPastActivities makeListPastActivities({
  required ActivityRepository repository,
  DateTime Function() now = DateTime.now,
}) =>
    () async {
      final before = now();
      final res = await repository.listPastActivities(before: before);
      return res.when(
        ok: (activities) {
          final past = [
            for (final a in activities)
              if (a.isOverAt(before)) a,
          ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
          return Result.ok(past);
        },
        err: Result.err,
      );
    };
