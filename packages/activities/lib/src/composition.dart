import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_activity_repository.dart';
import 'domain/usecases/list_activities.dart';
import 'presentation/activities_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class ActivitiesFeature {
  ActivitiesFeature(this.client);

  final SupabaseClient client;

  late final ListActivities _listActivities =
      makeListActivities(repository: SupabaseActivityRepository(client));

  Widget page({required String? careRecipientId}) =>
      ActivitiesPage(careRecipientId: careRecipientId, listActivities: _listActivities);
}
