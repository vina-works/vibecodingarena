/// Où en est le compte connecté avec le bouton SOS dans un cercle : s'il en est
/// l'aidant principal (seul appelé, voir « Numéro SOS » dans le glossaire), et
/// s'il a choisi d'y partager son numéro.
class PhoneSharing {
  const PhoneSharing({required this.isPrincipal, required this.shared});

  /// Aidant principal entré dans le cercle : le seul que le bouton SOS appelle.
  final bool isPrincipal;
  final bool shared;
}
