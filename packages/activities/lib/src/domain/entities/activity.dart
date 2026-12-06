/// Une animation publiée par une structure (voir « Activité » dans le glossaire).
class Activity {
  const Activity({
    required this.id,
    required this.title,
    required this.theme,
    required this.startsAt,
    required this.location,
    required this.capacity,
    this.photos = const [],
    this.endsAt,
    this.organizationAddress,
  });

  final String id;
  final String title;
  final String theme;

  /// Début de l'activité.
  final DateTime startsAt;

  /// Fin de l'activité. Null si on ne la connaît pas : le début fait alors foi.
  final DateTime? endsAt;

  final String location;

  /// Adresse de la structure qui organise l'activité. Null quand on ne l'a pas lue :
  /// seule la liste des activités à venir la charge, pour les suggestions.
  final String? organizationAddress;

  /// Nombre de places prévues par la structure, pas les places restantes.
  /// Null quand la source ne le donne pas (activité importée) : ce n'est pas zéro.
  final int? capacity;

  /// Adresses des photos publiées après l'activité, dans l'ordre de publication.
  /// Vide tant que la structure n'en a publié aucune.
  final List<String> photos;

  /// Terminée à [now] : sa fin (ou, à défaut, son début) est avant [now].
  /// Une activité commencée reste donc à venir jusqu'à sa fin.
  bool isOverAt(DateTime now) => (endsAt ?? startsAt).isBefore(now);

  /// Commencée mais pas terminée à [now]. Jamais vrai sans fin connue.
  bool isOngoingAt(DateTime now) => endsAt != null && !startsAt.isAfter(now) && !isOverAt(now);
}
