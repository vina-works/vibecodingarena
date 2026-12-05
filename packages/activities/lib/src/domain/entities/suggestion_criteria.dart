/// Ce qui sert à suggérer des activités pour une personne aidée : ses centres
/// d'intérêt et sa ville (voir « Suggestion d'activité » dans le glossaire).
/// Lu dans `care_recipients`, sans dépendre de la feature cercle (règle 8).
class SuggestionCriteria {
  const SuggestionCriteria({required this.interests, required this.city});

  /// Les centres d'intérêt (`care_recipients.interests`), tels que saisis.
  final List<String> interests;

  /// La ville du proche (`care_recipients.city`), null si elle n'est pas renseignée.
  final String? city;

  /// Rien d'utilisable : ni intérêt ni ville, une fois les blancs retirés.
  /// L'écran invite alors à les renseigner au lieu de montrer une section vide.
  bool get isEmpty => interests.every((i) => i.trim().isEmpty) && (city ?? '').trim().isEmpty;
}
