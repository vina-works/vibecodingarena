/// Un rendez-vous de l'agenda de la personne aidée : une activité ou une
/// visite qu'elle a acceptée (voir « Agenda » dans le glossaire).
class AgendaEntry {
  const AgendaEntry({
    required this.registrationId,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.location,
    required this.isVisit,
  });

  /// L'identifiant de l'inscription acceptée (`registrations.id`).
  final String registrationId;

  /// Le titre de l'activité. Pour une visite, il porte déjà le prénom du
  /// visiteur (« Visite de Marie »), posé par la base.
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;

  /// Facultatif pour une visite de la famille.
  final String? location;

  /// Vrai pour une visite (`activities.type = 'visite'`), faux pour une
  /// animation de structure.
  final bool isVisit;
}
