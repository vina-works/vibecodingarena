import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';
import '../entities/suggestion_criteria.dart';

/// Les activités de [upcoming] à suggérer selon [criteria] (règle de #28, voir
/// « Suggestion d'activité » dans le glossaire) :
/// - le thème est égal à un centre d'intérêt ;
/// - ou la ville apparaît dans le lieu de l'activité ou dans l'adresse de sa structure.
///
/// Les deux comparaisons passent par [comparisonKey] : elles ignorent la casse,
/// les accents, les espaces, les tirets et les apostrophes. Les activités qui
/// remplissent les deux critères passent en premier, puis par date.
List<Activity> suggestActivities(List<Activity> upcoming, SuggestionCriteria criteria) {
  // Un intérêt ou une ville vides après nettoyage seraient contenus partout.
  // Le thème suit la même normalisation que la ville : une seule règle à retenir.
  final interests = {
    for (final i in criteria.interests)
      if (comparisonKey(i).isNotEmpty) comparisonKey(i),
  };
  final city = comparisonKey(criteria.city ?? '');

  bool themeMatches(Activity a) => interests.contains(comparisonKey(a.theme));
  bool cityMatches(Activity a) =>
      city.isNotEmpty &&
      (comparisonKey(a.location).contains(city) || comparisonKey(a.organizationAddress ?? '').contains(city));

  final scored = [
    for (final a in upcoming)
      if (themeMatches(a) || cityMatches(a)) (activity: a, both: themeMatches(a) && cityMatches(a)),
  ]..sort((x, y) {
      if (x.both != y.both) return x.both ? -1 : 1;
      return x.activity.startsAt.compareTo(y.activity.startsAt);
    });
  return [for (final s in scored) s.activity];
}
