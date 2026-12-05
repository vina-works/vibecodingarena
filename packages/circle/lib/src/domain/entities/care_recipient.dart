/// Le proche âgé au centre d'un cercle familial (voir « Personne aidée » dans le glossaire).
class CareRecipient {
  const CareRecipient({required this.id, required this.fullName, this.city});

  final String id;
  final String fullName;

  /// La ville du proche, en texte libre, ou `null` si personne ne l'a saisie
  /// (voir « Ville du proche » dans le glossaire).
  final String? city;
}
