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
  final int capacity;
  final int registeredCount;
  final String theme;
  final List<String> photos;
  final bool stepFree;
  final bool companionWelcome;
  final DateTime? cancelledAt;
  final DateTime createdAt;

  bool get isCancelled => cancelledAt != null;

  int get remainingSeats =>
      (capacity - registeredCount).clamp(0, capacity);

  String get organizationTypeLabel => switch (organizationType) {
        'ccas' => 'CCAS',
        'ehpad' => 'EHPAD',
        'mairie' => 'Mairie',
        _ => 'Association',
      };
}
