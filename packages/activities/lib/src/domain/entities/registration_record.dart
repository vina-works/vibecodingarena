/// Statut d'une inscription dans le schéma SQL `public.registrations`.
enum RegistrationStatus {
  proposee('proposee', 'En attente de la réponse'),
  acceptee('acceptee', 'Acceptée par le proche'),
  refusee('refusee', 'Refusée par le proche');

  const RegistrationStatus(this.sqlValue, this.label);

  final String sqlValue;
  final String label;

  static RegistrationStatus fromName(String? value) =>
      RegistrationStatus.values.firstWhere(
        (s) => s.sqlValue == value,
        orElse: () => RegistrationStatus.proposee,
      );
}

/// Détail d'une inscription d'une personne aidée à une activité.
class RegistrationRecord {
  const RegistrationRecord({
    required this.id,
    required this.activityId,
    required this.activityTitle,
    required this.activityStartsAt,
    required this.activityEndsAt,
    required this.activityLocation,
    required this.activityPhotos,
    required this.careRecipientId,
    required this.careRecipientName,
    required this.registeredBy,
    required this.status,
    required this.createdAt,
    this.taskId,
  });

  final String id;
  final String activityId;
  final String activityTitle;
  final DateTime activityStartsAt;
  final DateTime activityEndsAt;
  final String activityLocation;
  final List<String> activityPhotos;
  final String careRecipientId;
  final String careRecipientName;
  final String registeredBy;
  final String? taskId;
  final RegistrationStatus status;
  final DateTime createdAt;
}
