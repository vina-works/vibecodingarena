import 'package:flutter/material.dart';

import '../domain/entities/app_notification.dart';
import 'notifications_controller.dart';

/// Centre d'alertes pour les familles et les structures partenaires.
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.controller});

  final NotificationsController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Text(
                        'Notifications et rappels',
                        style: theme.textTheme.headlineSmall,
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: controller.simulateReminder,
                            icon: const Icon(Icons.notifications_active_outlined),
                            label: const Text('Simuler un rappel'),
                          ),
                          IconButton(
                            tooltip: 'Actualiser',
                            onPressed:
                                controller.loading ? null : controller.load,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (controller.simulatedReminder != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: MaterialBanner(
                        content: Text(controller.simulatedReminder!),
                        leading: const Icon(Icons.alarm),
                        actions: [
                          TextButton(
                            onPressed: controller.dismissSimulatedReminder,
                            child: const Text('Fermer'),
                          ),
                        ],
                      ),
                    ),
                  if (controller.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          controller.error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (controller.loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (controller.notifications.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Aucune alerte en attente. Tout est à jour.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else
                    ...controller.notifications.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _NotificationCard(item: item),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item});

  final AppNotification item;

  @override
  Widget build(BuildContext context) {
    final (icon, bg, fg) = switch (item.severity) {
      NotificationSeverity.urgent => (
          Icons.warning_amber_rounded,
          Colors.red.shade100,
          Colors.red.shade900,
        ),
      NotificationSeverity.warning => (
          Icons.schedule_outlined,
          Colors.amber.shade100,
          Colors.amber.shade900,
        ),
      NotificationSeverity.info => (
          Icons.info_outline,
          Colors.blue.shade100,
          Colors.blue.shade900,
        ),
    };

    final audienceLabel = item.audience == NotificationAudience.organizer
        ? 'Structure'
        : 'Famille';

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: bg,
          foregroundColor: fg,
          child: Icon(icon),
        ),
        title: Text(item.title),
        subtitle: Text(item.message),
        trailing: Chip(label: Text(audienceLabel)),
      ),
    );
  }
}
