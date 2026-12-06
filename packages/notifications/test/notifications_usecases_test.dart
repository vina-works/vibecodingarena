import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_notifications/src/domain/notification_rules.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeNotificationRepository implements NotificationRepository {
  _FakeNotificationRepository(this.items, {this.failWith});

  final List<AppNotification> items;
  final AppError? failWith;

  @override
  Future<Result<List<AppNotification>>> listNotifications() async {
    if (failWith != null) return Result.err(failWith!);
    return Result.ok(List.of(items));
  }
}

void main() {
  group('buildNotificationsFromSnapshot', () {
    final now = DateTime.utc(2026, 12, 5, 12);

    test('signale les propositions en attente, accompagnants manquants et photos',
        () {
      final alerts = buildNotificationsFromSnapshot(
        now: now,
        hasFamilyCircle: true,
        familyRegistrations: [
          FamilyRegistrationAlertInput(
            registrationId: 'r1',
            activityTitle: 'Atelier chant',
            careRecipientName: 'Simone',
            startsAt: now.add(const Duration(hours: 24)),
            status: 'proposee',
            photosCount: 0,
            createdAt: now,
          ),
          FamilyRegistrationAlertInput(
            registrationId: 'r2',
            activityTitle: 'Gym douce',
            careRecipientName: 'Simone',
            startsAt: now.add(const Duration(hours: 12)),
            status: 'acceptee',
            photosCount: 2,
            createdAt: now,
            hasAssignedEscort: false,
          ),
        ],
        organizerActivities: [
          OrganizerActivityAlertInput(
            activityId: 'a1',
            title: 'Jeux de société',
            startsAt: now.add(const Duration(days: 2)),
            capacity: 10,
            activeRegistrationsCount: 9,
          ),
        ],
      );

      expect(
        alerts.any((a) => a.title.contains('Accompagnement sans personne')),
        isTrue,
      );
      expect(
        alerts.any((a) => a.title.contains('Réponse attendue')),
        isTrue,
      );
      expect(
        alerts.any((a) => a.title.contains('Photos disponibles')),
        isTrue,
      );
      expect(
        alerts.any((a) => a.title.contains('Activité bientôt complète')),
        isTrue,
      );
    });

    test("une activité sans nombre de places ne déclenche pas d'alerte « complète »", () {
      final alerts = buildNotificationsFromSnapshot(
        now: now,
        hasFamilyCircle: true,
        familyRegistrations: const [],
        organizerActivities: [
          OrganizerActivityAlertInput(
            activityId: 'a2',
            title: 'Marché de Noël',
            startsAt: now.add(const Duration(days: 3)),
            capacity: null,
            activeRegistrationsCount: 4,
          ),
        ],
      );

      expect(alerts.any((a) => a.title.contains('bientôt complète')), isFalse);
      final registrations = alerts.singleWhere((a) => a.id == 'org-reg-a2');
      expect(registrations.message, '4 participant(s) enregistré(s).');
    });

    test("signale l'absence d'activité à venir pour un cercle actif", () {
      final alerts = buildNotificationsFromSnapshot(
        now: now,
        hasFamilyCircle: true,
        familyRegistrations: const [],
        organizerActivities: const [],
      );

      expect(alerts.single.id, 'no-upcoming-activity');
    });
  });

  testWidgets('affiche les alertes et permet de simuler un rappel',
      (tester) async {
    final ctrl = NotificationsController(
      NotificationsUseCases.fromRepository(
        _FakeNotificationRepository([
          AppNotification(
            id: '1',
            title: 'Atelier chant',
            message: "Réponse attendue de Simone.",
            severity: NotificationSeverity.warning,
            audience: NotificationAudience.family,
            createdAt: DateTime.utc(2026, 12, 5),
          ),
        ]),
      ),
    );
    await ctrl.load();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NotificationsPage(controller: ctrl)),
      ),
    );

    expect(find.text('Atelier chant'), findsOneWidget);
    await tester.tap(find.text('Simuler un rappel'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        "Rappel (H-1) : n'oublie pas d'accompagner ton proche à son activité.",
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    expect(ctrl.simulatedReminder, isNull);
    expect(ctrl.badgeCount, 1);
  });

  testWidgets('affiche l état vide, les sévérités et les erreurs',
      (tester) async {
    final ctrl = NotificationsController(
      NotificationsUseCases.fromRepository(
        _FakeNotificationRepository([
          AppNotification(
            id: 'u1',
            title: 'Urgence',
            message: 'Msg urgent',
            severity: NotificationSeverity.urgent,
            audience: NotificationAudience.family,
            createdAt: DateTime.utc(2026, 12, 5),
          ),
          AppNotification(
            id: 'i1',
            title: 'Info structure',
            message: 'Msg info',
            severity: NotificationSeverity.info,
            audience: NotificationAudience.organizer,
            createdAt: DateTime.utc(2026, 12, 5),
          ),
        ]),
      ),
    );
    await ctrl.load();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NotificationsPage(controller: ctrl)),
      ),
    );
    expect(find.text('Urgence'), findsOneWidget);
    expect(find.text('Structure'), findsOneWidget);

    final emptyCtrl = NotificationsController(
      NotificationsUseCases.fromRepository(
        _FakeNotificationRepository(
          const [],
          failWith: const AppError(AppErrorCode.unexpected, 'Panne réseau'),
        ),
      ),
    );
    await emptyCtrl.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NotificationsPage(controller: emptyCtrl)),
      ),
    );
    expect(find.text('Panne réseau'), findsOneWidget);
    expect(find.text('Aucune alerte en attente. Tout est à jour.'), findsOneWidget);
  });
}
