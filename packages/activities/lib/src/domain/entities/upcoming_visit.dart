/// Une visite acceptée par la personne aidée, à venir (voir « Visite » dans le
/// glossaire) : ce que l'app Aîné lui montre dans « Prochaines visites ».
class UpcomingVisit {
  const UpcomingVisit({
    required this.registrationId,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.location,
  });

  /// L'identifiant de l'inscription (`registrations.id`).
  final String registrationId;

  /// « Visite de `prénom` » : la base écrit le titre, le visiteur y est toujours nommé.
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;

  /// Vide pour une visite de la famille, qui n'a pas de lieu.
  final String location;
}
