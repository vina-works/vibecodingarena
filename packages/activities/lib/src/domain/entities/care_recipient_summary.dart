/// Résumé d'une personne aidée visible dans le cercle familial.
class CareRecipientSummary {
  const CareRecipientSummary({
    required this.id,
    required this.fullName,
    this.interests = const [],
  });

  final String id;
  final String fullName;
  final List<String> interests;
}
