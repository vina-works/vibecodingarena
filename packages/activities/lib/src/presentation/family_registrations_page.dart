import 'package:flutter/material.dart';

import '../domain/entities/registration_record.dart';
import 'activities_controller.dart';
import 'date_format.dart';
import 'participant_photos_dialog.dart';

/// Suivi des propositions d'activités pour les proches du cercle familial.
class FamilyRegistrationsPage extends StatelessWidget {
  const FamilyRegistrationsPage({super.key, required this.controller});

  final ActivitiesController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.loadingRegistrations) {
          return const Center(child: CircularProgressIndicator());
        }

        final items = controller.myRegistrations;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Propositions et accompagnements',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Valide le choix de ton proche et retrouve les photos des ateliers.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (controller.info != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          controller.info!,
                          style: TextStyle(color: theme.colorScheme.primary),
                        ),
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
                  if (items.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 32,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.volunteer_activism_outlined,
                              size: 40,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              "Aucune activité proposée pour le moment. Ouvre le catalogue pour choisir une activité adaptée à ton proche.",
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...items.map(
                      (reg) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _RegistrationCard(
                          registration: reg,
                          busy: controller.busy,
                          onAccept: () => controller.respondToProposal(
                            registration: reg,
                            accepted: true,
                          ),
                          onDecline: () => controller.respondToProposal(
                            registration: reg,
                            accepted: false,
                          ),
                          onOpenPhotos: () => showDialog<void>(
                            context: context,
                            builder: (_) => ParticipantPhotosDialog(
                              activityTitle: reg.activityTitle,
                              photos: reg.activityPhotos,
                            ),
                          ),
                        ),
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

class _RegistrationCard extends StatelessWidget {
  const _RegistrationCard({
    required this.registration,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
    required this.onOpenPhotos,
  });

  final RegistrationRecord registration;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onOpenPhotos;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // Couleurs du thème plutôt qu'en dur : elles restent lisibles en sombre.
    final (bg, fg, statusText) = switch (registration.status) {
      RegistrationStatus.proposee => (
          cs.secondaryContainer,
          cs.onSecondaryContainer,
          "En attente de l'accord de ${registration.careRecipientName}",
        ),
      RegistrationStatus.acceptee => (
          cs.primaryContainer,
          cs.onPrimaryContainer,
          'Acceptée par ${registration.careRecipientName}',
        ),
      RegistrationStatus.refusee => (
          cs.surfaceContainerHighest,
          cs.onSurfaceVariant,
          'Refusée par ${registration.careRecipientName}',
        ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  registration.activityTitle,
                  style: theme.textTheme.titleMedium,
                ),
                Chip(
                  backgroundColor: bg,
                  label: Text(statusText, style: TextStyle(color: fg)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              formatActivitySlot(
                registration.activityStartsAt,
                registration.activityEndsAt,
              ),
            ),
            if (registration.activityLocation.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                registration.activityLocation,
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            if (registration.status == RegistrationStatus.proposee)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: busy ? null : onAccept,
                    child: const Text("L'aîné accepte"),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : onDecline,
                    child: const Text("L'aîné refuse"),
                  ),
                ],
              ),
            if (registration.status == RegistrationStatus.acceptee)
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Tâche au planning : Accompagner ${registration.careRecipientName}',
                      style: TextStyle(color: cs.onPrimaryContainer),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: onOpenPhotos,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      'Voir les photos (${registration.activityPhotos.length})',
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
