import 'entities/app_notification.dart';

/// Données brutes d'une inscription utilisées pour calculer les alertes famille.
class FamilyRegistrationAlertInput {
  const FamilyRegistrationAlertInput({
    required this.registrationId,
    required this.activityTitle,
    required this.careRecipientName,
    required this.startsAt,
    required this.status,
    required this.photosCount,
    required this.createdAt,
    this.hasAssignedEscort = false,
  });

  final String registrationId;
  final String activityTitle;
  final String careRecipientName;
  final DateTime startsAt;
  final String status;
  final int photosCount;
  final DateTime createdAt;
  final bool hasAssignedEscort;
}

/// Données brutes d'une activité utilisées pour calculer les alertes structure.
class OrganizerActivityAlertInput {
  const OrganizerActivityAlertInput({
    required this.activityId,
    required this.title,
    required this.startsAt,
    required this.capacity,
    required this.activeRegistrationsCount,
  });

  final String activityId;
  final String title;
  final DateTime startsAt;
  /// Null quand la source ne donne pas les places (activité importée).
  final int? capacity;
  final int activeRegistrationsCount;
}

/// Construit la liste des alertes pertinentes pour la famille et la structure.
List<AppNotification> buildNotificationsFromSnapshot({
  required DateTime now,
  required List<FamilyRegistrationAlertInput> familyRegistrations,
  required List<OrganizerActivityAlertInput> organizerActivities,
  required bool hasFamilyCircle,
}) {
  final alerts = <AppNotification>[];
  var upcomingAcceptedCount = 0;

  for (final item in familyRegistrations) {
    if (item.status == 'proposee') {
      alerts.add(
        AppNotification(
          id: 'pending-${item.registrationId}',
          title: "Réponse attendue de ${item.careRecipientName}",
          message:
              "La proposition pour ${item.activityTitle} attend l'accord de ton proche.",
          severity: NotificationSeverity.warning,
          audience: NotificationAudience.family,
          createdAt: item.createdAt,
        ),
      );
      continue;
    }

    if (item.status == 'acceptee') {
      final delta = item.startsAt.difference(now);
      if (delta.inHours >= -2) {
        upcomingAcceptedCount++;
      }

      if (!item.hasAssignedEscort && delta.inHours >= -2) {
        alerts.add(
          AppNotification(
            id: 'escort-${item.registrationId}',
            title: "Accompagnement sans personne : ${item.activityTitle}",
            message:
                "Personne n'est encore assigné pour accompagner ${item.careRecipientName}.",
            severity: NotificationSeverity.urgent,
            audience: NotificationAudience.family,
            createdAt: item.createdAt,
          ),
        );
      }

      if (delta.inHours >= 0 && delta.inHours <= 48) {
        alerts.add(
          AppNotification(
            id: 'soon-${item.registrationId}',
            title: "Activité proche : ${item.activityTitle}",
            message:
                "${item.careRecipientName} participe bientôt. Pense à vérifier l'accompagnement.",
            severity: NotificationSeverity.info,
            audience: NotificationAudience.family,
            createdAt: item.createdAt,
          ),
        );
      }

      if (item.photosCount > 0) {
        alerts.add(
          AppNotification(
            id: 'photos-${item.registrationId}',
            title: "Photos disponibles : ${item.activityTitle}",
            message:
                "${item.photosCount} photo(s) publiée(s) pour les participants.",
            severity: NotificationSeverity.info,
            audience: NotificationAudience.family,
            createdAt: item.createdAt,
          ),
        );
      }
    }
  }

  if (hasFamilyCircle && upcomingAcceptedCount == 0) {
    alerts.add(
      AppNotification(
        id: 'no-upcoming-activity',
        title: 'Aucune activité à venir',
        message:
            'Consulte le catalogue pour proposer une sortie adaptée à ton proche.',
        severity: NotificationSeverity.warning,
        audience: NotificationAudience.family,
        createdAt: now,
      ),
    );
  }

  for (final act in organizerActivities) {
    if (act.activeRegistrationsCount > 0) {
      alerts.add(
        AppNotification(
          id: 'org-reg-${act.activityId}',
          title: "Inscriptions sur ${act.title}",
          message:
              act.capacity == null
                  ? "${act.activeRegistrationsCount} participant(s) enregistré(s)."
                  : "${act.activeRegistrationsCount} participant(s) enregistré(s) sur ${act.capacity} places.",
          severity: NotificationSeverity.info,
          audience: NotificationAudience.organizer,
          createdAt: act.startsAt,
        ),
      );
    }

    final capacity = act.capacity;
    // Sans nombre de places, on ne sait pas si l'activité se remplit.
    if (capacity == null) continue;
    final remaining = capacity - act.activeRegistrationsCount;
    if (remaining <= 2 && act.startsAt.isAfter(now)) {
      alerts.add(
        AppNotification(
          id: 'org-full-${act.activityId}',
          title: "Activité bientôt complète : ${act.title}",
          message: remaining <= 0
              ? 'Toutes les places sont prises.'
              : 'Il reste seulement $remaining place(s).',
          severity: NotificationSeverity.warning,
          audience: NotificationAudience.organizer,
          createdAt: act.startsAt,
        ),
      );
    }
  }

  alerts.sort((a, b) {
    final severityCmp = b.severity.index.compareTo(a.severity.index);
    if (severityCmp != 0) return severityCmp;
    return b.createdAt.compareTo(a.createdAt);
  });

  return alerts;
}
