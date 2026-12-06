/// Activité publiée par une structure partenaire, avec ses informations d'organisation.
class ManagedActivity {
  const ManagedActivity({
    required this.id,
    required this.organizationId,
    required this.organizationName,
    required this.organizationType,
    required this.title,
    required this.description,
    required this.startsAt,
    required this.endsAt,
    required this.location,
    required this.capacity,
    required this.registeredCount,
    required this.theme,
    required this.photos,
    required this.createdAt,
    this.stepFree = false,
    this.companionWelcome = true,
    this.cancelledAt,
  });

  final String id;
  final String organizationId;
  final String organizationName;
  final String organizationType;
  final String title;
  final String description;
  final DateTime startsAt;
  final DateTime endsAt;
  final String location;
  /// Null quand la source ne donne pas les places (activité importée).
  final int? capacity;
  final int registeredCount;
  final String theme;
  final List<String> photos;
  final bool stepFree;
  final bool companionWelcome;
  final DateTime? cancelledAt;
  final DateTime createdAt;

  bool get isCancelled => cancelledAt != null;

  /// Places restantes ; null si le nombre de places n'est pas communiqué.
  int? get remainingSeats {
    final total = capacity;
    return total == null ? null : (total - registeredCount).clamp(0, total);
  }

  String get organizationTypeLabel => switch (organizationType) {
        'ccas' => 'CCAS',
        'ehpad' => 'EHPAD',
        'mairie' => 'Mairie',
        'office_tourisme' => 'Office de tourisme',
        'collectivite' => 'Collectivité',
        'lieu_culturel' => 'Lieu culturel',
        'mediatheque' => 'Médiathèque',
        'autre' => 'Structure',
        _ => 'Association',
      };
}
