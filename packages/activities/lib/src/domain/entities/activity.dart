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
  });

  final String id;
  final String title;
  final String theme;

  /// Début de l'activité. C'est lui qui dit si elle est à venir ou passée.
  final DateTime startsAt;

  final String location;

  /// Nombre de places prévues par la structure, pas les places restantes.
  final int capacity;

  /// Adresses des photos publiées après l'activité, dans l'ordre de publication.
  /// Vide tant que la structure n'en a publié aucune.
  final List<String> photos;
}
