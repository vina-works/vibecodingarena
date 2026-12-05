import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_activity_repository.dart';
import 'data/repositories/supabase_registration_repository.dart';
import 'data/repositories/supabase_suggestion_criteria_repository.dart';
import 'domain/usecases/list_activities.dart';
import 'domain/usecases/list_past_activities.dart';
import 'domain/usecases/propose_activity.dart';
import 'domain/usecases/load_suggestion_criteria.dart';
import 'presentation/activities_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class ActivitiesFeature {
  ActivitiesFeature(this.client);

  final SupabaseClient client;

  late final _repository = SupabaseActivityRepository(client);
  late final ListActivities _listActivities = makeListActivities(repository: _repository);
  late final ListPastActivities _listPastActivities = makeListPastActivities(repository: _repository);
  late final ProposeActivity _proposeActivity =
      makeProposeActivity(repository: SupabaseRegistrationRepository(client));
  late final LoadSuggestionCriteria _loadSuggestionCriteria =
      makeLoadSuggestionCriteria(repository: SupabaseSuggestionCriteriaRepository(client));

  Widget page({required String? careRecipientId}) => ActivitiesPage(
        careRecipientId: careRecipientId,
        listActivities: _listActivities,
        listPastActivities: _listPastActivities,
        proposeActivity: _proposeActivity,
        loadSuggestionCriteria: _loadSuggestionCriteria,
      );
}
