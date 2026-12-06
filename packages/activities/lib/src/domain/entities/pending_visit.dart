/// Une visite que l'utilisateur a proposée et à laquelle la personne aidée n'a
/// pas encore répondu (voir « Retrait d'une visite » dans le glossaire).
class PendingVisit {
  const PendingVisit({
    required this.activityId,
    required this.startsAt,
    required this.endsAt,
    required this.location,
  });

  /// L'identifiant de l'activité de la visite (`activities.id`), celui que
  /// `withdraw_visit` attend.
  final String activityId;
  final DateTime startsAt;
  final DateTime endsAt;

  /// Vide quand la visite n'a pas de lieu.
  final String location;
}
