import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';
import '../entities/suggestion_criteria.dart';
import '../repositories/suggestion_criteria_repository.dart';
import 'list_activities.dart';

typedef LoadSuggestionCriteria = Future<Result<SuggestionCriteria>> Function(String careRecipientId);

/// Lit les centres d'intérêt et la ville d'une personne aidée, pour [suggestActivities].
LoadSuggestionCriteria makeLoadSuggestionCriteria({required SuggestionCriteriaRepository repository}) =>
    (careRecipientId) => repository.suggestionCriteria(careRecipientId: careRecipientId);

/// Les activités de [upcoming] à suggérer selon [criteria] (règle de #28, voir
/// « Suggestion d'activité » dans le glossaire) :
/// - le thème est égal à un centre d'intérêt ;
/// - ou la ville apparaît dans le lieu de l'activité ou dans l'adresse de sa structure.
///
/// Les deux comparaisons ignorent la casse, les accents et les espaces. Les
/// activités qui remplissent les deux critères passent en premier, puis par date.
List<Activity> suggestActivities(List<Activity> upcoming, SuggestionCriteria criteria) {
  // Un intérêt ou une ville vides après nettoyage seraient contenus partout.
  final interests = {
    for (final i in criteria.interests)
      if (_key(i).isNotEmpty) _key(i),
  };
  final city = _key(criteria.city ?? '');

  bool themeMatches(Activity a) => interests.contains(_key(a.theme));
  bool cityMatches(Activity a) =>
      city.isNotEmpty &&
      (_key(a.location).contains(city) || _key(a.organizationAddress ?? '').contains(city));

  final scored = [
    for (final a in upcoming)
      if (themeMatches(a) || cityMatches(a)) (activity: a, both: themeMatches(a) && cityMatches(a)),
  ]..sort((x, y) {
      if (x.both != y.both) return x.both ? -1 : 1;
      return x.activity.startsAt.compareTo(y.activity.startsAt);
    });
  return [for (final s in scored) s.activity];
}

final _spaces = RegExp(r'\s+');

String _key(String text) => normalizeForSearch(text).replaceAll(_spaces, '');
