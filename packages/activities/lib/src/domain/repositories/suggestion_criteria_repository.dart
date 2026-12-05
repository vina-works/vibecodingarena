import 'package:vca_shared/vca_shared.dart';

import '../entities/suggestion_criteria.dart';

/// Contrat que la couche data doit implémenter pour lire les critères des suggestions.
abstract interface class SuggestionCriteriaRepository {
  /// Les centres d'intérêt et la ville de la personne aidée [careRecipientId].
  /// Rend une erreur si la base ne la montre pas au compte connecté.
  Future<Result<SuggestionCriteria>> suggestionCriteria({required String careRecipientId});
}
