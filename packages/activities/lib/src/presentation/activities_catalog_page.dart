import 'package:flutter/material.dart';

import '../domain/entities/managed_activity.dart';
import 'activities_controller.dart';
import 'date_format.dart';
import 'propose_activity_dialog.dart';

/// Catalogue public des activités pour les familles et les structures.
class ActivitiesCatalogPage extends StatefulWidget {
  const ActivitiesCatalogPage({super.key, required this.controller});

  final ActivitiesController controller;

  @override
  State<ActivitiesCatalogPage> createState() => _ActivitiesCatalogPageState();
}

class _ActivitiesCatalogPageState extends State<ActivitiesCatalogPage> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchCtrl.text = widget.controller.searchQuery;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _applySearch() {
    widget.controller.loadCatalog(search: _searchCtrl.text);
  }

  Future<void> _openPropose(ManagedActivity activity) async {
    widget.controller.error = null;
    widget.controller.info = null;
    await showDialog<bool>(
      context: context,
      builder: (_) => ProposeActivityDialog(
        controller: widget.controller,
        activity: activity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Catalogue des activités',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Découvre les ateliers proposés près de chez ton proche.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _applySearch(),
                          decoration: const InputDecoration(
                            labelText: 'Rechercher une activité ou un lieu',
                            prefixIcon: Icon(Icons.search),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: ctrl.loadingCatalog ? null : _applySearch,
                        child: const Text('Chercher'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Tous'),
                        selected: ctrl.selectedTheme == null,
                        onSelected: (_) => ctrl.clearThemeFilter(),
                      ),
                      ...activityThemes.map(
                        (t) => ChoiceChip(
                          label: Text(t),
                          selected: ctrl.selectedTheme == t,
                          onSelected: (_) => ctrl.loadCatalog(theme: t),
                        ),
                      ),
                    ],
                  ),
                  if (ctrl.info != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          ctrl.info!,
                          style: TextStyle(color: theme.colorScheme.primary),
                        ),
                      ),
                    ),
                  if (ctrl.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          ctrl.error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (ctrl.loadingCatalog)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (ctrl.catalog.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            const Text(
                              'Aucune activité ne correspond à cette recherche.',
                              textAlign: TextAlign.center,
                            ),
                            if (ctrl.selectedTheme != null ||
                                _searchCtrl.text.trim().isNotEmpty) ...[
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: () {
                                  _searchCtrl.clear();
                                  ctrl.loadCatalog(search: '', theme: '');
                                },
                                child: const Text('Réinitialiser les filtres'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final columns = width >= 1000
                            ? 3
                            : (width >= 620 ? 2 : 1);
                        const spacing = 16.0;
                        final cardWidth =
                            (width - spacing * (columns - 1)) / columns;
                        return Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: ctrl.catalog
                              .map(
                                (activity) => SizedBox(
                                  width: cardWidth,
                                  child: _ActivityCard(
                                    activity: activity,
                                    onPropose: () => _openPropose(activity),
                                  ),
                                ),
                              )
                              .toList(),
                        );
                      },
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

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.activity,
    required this.onPropose,
  });

  final ManagedActivity activity;
  final VoidCallback onPropose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seats = activity.remainingSeats;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(label: Text(activity.theme)),
                if (seats == null)
                  Text('Places non communiquées', style: theme.textTheme.bodyMedium)
                else
                  Text(
                    seats > 0
                        ? '$seats place(s) disponible(s)'
                        : 'Complet',
                    style: TextStyle(
                      color: seats > 0
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(activity.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '${activity.organizationName} (${activity.organizationTypeLabel})',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(formatActivitySlot(activity.startsAt, activity.endsAt)),
            const SizedBox(height: 4),
            Text(activity.location, style: theme.textTheme.bodySmall),
            if (activity.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                activity.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: seats == null || seats > 0 ? onPropose : null,
              child: const Text('Proposer à mon proche'),
            ),
          ],
        ),
      ),
    );
  }
}
