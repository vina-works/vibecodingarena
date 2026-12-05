import 'package:vca_shared/vca_shared.dart';

import '../entities/suggestion_criteria.dart';
import '../repositories/suggestion_criteria_repository.dart';

typedef LoadSuggestionCriteria = Future<Result<SuggestionCriteria>> Function(String careRecipientId);

/// Lit les centres d'intérêt et la ville d'une personne aidée, pour `suggestActivities`.
LoadSuggestionCriteria makeLoadSuggestionCriteria({required SuggestionCriteriaRepository repository}) =>
    (careRecipientId) => repository.suggestionCriteria(careRecipientId: careRecipientId);
