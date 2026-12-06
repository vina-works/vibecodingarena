import 'package:flutter/material.dart';

import '../domain/entities/monthly_recap.dart';
import 'recap_controller.dart';

/// Section réutilisable affichant les Carnets du mois d'une personne aidée
/// (utilisable dans l'app Partenaire, l'app Famille et l'app Aîné).
class MonthlyRecapsSection extends StatelessWidget {
  const MonthlyRecapsSection({
    super.key,
    required this.controller,
    required this.careRecipientId,
    this.allowGenerate = false,
    this.onOpenUrl,
  });

  final RecapController controller;
  final String careRecipientId;
  final bool allowGenerate;
  final RecapUrlOpener? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final months = controller.availableMonths;
        final selectedMonth = months.contains(controller.selectedPeriodMonth)
            ? controller.selectedPeriodMonth
            : months.first;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (allowGenerate)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 260,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: selectedMonth,
                          decoration: const InputDecoration(
                            labelText: 'Mois à générer',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            for (final month in months)
                              DropdownMenuItem(
                                value: month,
                                child: Text(formatFrenchPeriodMonth(month)),
                              ),
                          ],
                          onChanged: controller.generating
                              ? null
                              : (value) {
                                  if (value != null) {
                                    controller.selectPeriodMonth(value);
                                  }
                                },
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: controller.generating
                            ? null
                            : () => controller.generateSelectedMonth(
                                  careRecipientId: careRecipientId,
                                ),
                        icon: controller.generating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.picture_as_pdf_outlined),
                        label: Text(
                          controller.generating
                              ? 'Génération en cours...'
                              : 'Générer le carnet',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (controller.error != null) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    controller.error!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ),
            ],
            if (controller.notice != null) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        controller.notice!,
                        style: TextStyle(
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                      if (controller.readyUrl != null) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () =>
                              controller.openReadyUrl(onOpenUrl: onOpenUrl),
                          icon: const Icon(Icons.open_in_new),
                          label: const Text('Ouvrir le lien'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (controller.loadingRecaps)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (controller.recaps.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Aucun Carnet du mois disponible pour le moment.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              )
            else
              for (final recap in controller.recaps) ...[
                _RecapCard(
                  recap: recap,
                  opening: controller.openingPath == recap.storagePath,
                  onOpen: () => controller.openRecap(recap, onOpenUrl: onOpenUrl),
                ),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }
}

class _RecapCard extends StatelessWidget {
  const _RecapCard({
    required this.recap,
    required this.opening,
    required this.onOpen,
  });

  final MonthlyRecap recap;
  final bool opening;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = recap.summaryStats;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recap.title,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Période : ${recap.periodLabel}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  onPressed: opening ? null : onOpen,
                  icon: opening
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_outlined),
                  label: const Text('Ouvrir le PDF'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text('${stats.activitiesCount} activité(s)')),
                Chip(label: Text('${stats.journalEntriesCount} nouvelle(s)')),
                Chip(
                  label: Text(
                    '${stats.tasksDoneCount}/${stats.tasksTotalCount} tâche(s)',
                  ),
                ),
                if (stats.photosCount > 0)
                  Chip(label: Text('${stats.photosCount} photo(s)')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
