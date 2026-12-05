import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class ActivityRepository {
  /// Activités qui commencent à [from] ou après, la plus proche en premier.
  Future<Result<List<Activity>>> listUpcomingActivities({required DateTime from});

  /// Activités qui ont commencé avant [before], avec leurs photos, la plus récente en premier.
  Future<Result<List<Activity>>> listPastActivities({required DateTime before});
}
