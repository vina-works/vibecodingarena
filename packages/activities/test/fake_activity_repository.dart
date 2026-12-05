import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/domain/repositories/activity_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
/// Il rend [result] tel quel, sans filtrer, pour vérifier que le use case filtre.
class FakeActivityRepository implements ActivityRepository {
  FakeActivityRepository(this.result);

  final Result<List<Activity>> result;
  int calls = 0;
  DateTime? lastFrom;

  @override
  Future<Result<List<Activity>>> listUpcomingActivities({required DateTime from}) async {
    calls++;
    lastFrom = from;
    return result;
  }
}

Activity activity(
  String title,
  DateTime startsAt, {
  String theme = 'Loisirs',
  String location = 'Salle des fêtes',
  int capacity = 12,
}) =>
    Activity(
      id: title,
      title: title,
      theme: theme,
      startsAt: startsAt,
      location: location,
      capacity: capacity,
    );
