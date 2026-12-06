/// Le proche âgé au centre d'un cercle familial (voir « Personne aidée » dans le glossaire).
class CareRecipient {
  const CareRecipient({
    required this.id,
    required this.fullName,
    this.city,
    this.interests = const [],
    this.hasElderAccount = false,
  });

  final String id;
  final String fullName;

  /// La ville du proche, en texte libre, ou `null` si personne ne l'a saisie
  /// (voir « Ville du proche » dans le glossaire).
  final String? city;

  /// Les centres d'intérêt du proche, dans l'ordre de saisie, vide si personne
  /// n'en a saisi (voir « Centre d'intérêt » dans le glossaire).
  final List<String> interests;

  /// Vrai quand un compte Aîné est déjà lié à la personne aidée (voir « Compte Aîné lié »
  /// dans le glossaire). Sert à ne plus proposer d'en créer un.
  final bool hasElderAccount;
}
