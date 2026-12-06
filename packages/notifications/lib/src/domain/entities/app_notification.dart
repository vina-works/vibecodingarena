/// Niveau de priorité d'une alerte affichée dans l'application.
enum NotificationSeverity {
  info,
  warning,
  urgent,
}

/// Public cible de l'alerte.
enum NotificationAudience {
  family,
  organizer,
}

/// Alerte destinée à la famille ou à la structure partenaire.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.severity,
    required this.audience,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String message;
  final NotificationSeverity severity;
  final NotificationAudience audience;
  final DateTime createdAt;
}
