/// Un membre du cercle qui peut être désigné payeur d'une dépense
/// (voir « Payeur » dans le glossaire).
class Payer {
  const Payer({required this.profileId, this.displayName});

  /// Profil du membre, la valeur posée dans `tasks.paid_by`.
  final String profileId;

  /// Pseudo du membre. Null quand la base ne le laisse pas lire.
  final String? displayName;

  @override
  bool operator ==(Object other) =>
      other is Payer && other.profileId == profileId && other.displayName == displayName;

  @override
  int get hashCode => Object.hash(profileId, displayName);
}
