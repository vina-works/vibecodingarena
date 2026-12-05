import 'package:flutter/material.dart';
import 'package:vca_organizations/vca_organizations.dart';

import '../domain/entities/managed_activity.dart';
import 'activities_controller.dart';
import 'date_format.dart';
import 'organizer_activity_detail_dialog.dart';
import 'publish_activity_dialog.dart';

/// Espace association / mairie : inscription de structure, publication et suivi.
class OrganizerSpacePage extends StatefulWidget {
  const OrganizerSpacePage({
    super.key,
    required this.organizationController,
    required this.activitiesController,
  });

  final OrganizationController organizationController;
  final ActivitiesController activitiesController;

  @override
  State<OrganizerSpacePage> createState() => _OrganizerSpacePageState();
}

class _OrganizerSpacePageState extends State<OrganizerSpacePage> {
  bool _editingOrg = false;
  String? _loadedOrgId;

  @override
  void initState() {
    super.initState();
    _syncActivities();
    widget.organizationController.addListener(_syncActivities);
  }

  @override
  void didUpdateWidget(covariant OrganizerSpacePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.organizationController != widget.organizationController) {
      oldWidget.organizationController.removeListener(_syncActivities);
      widget.organizationController.addListener(_syncActivities);
      _syncActivities();
    }
  }

  @override
  void dispose() {
    widget.organizationController.removeListener(_syncActivities);
    super.dispose();
  }

  void _syncActivities() {
    final org = widget.organizationController.organization;
    if (org != null && org.id != _loadedOrgId) {
      _loadedOrgId = org.id;
      widget.activitiesController.loadOrganizationActivities(org.id);
    }
  }

  Future<void> _openPublishDialog(
    Organization org, {
    ManagedActivity? initialActivity,
  }) async {
    widget.activitiesController.error = null;
    widget.activitiesController.info = null;
    await showDialog<bool>(
      context: context,
      builder: (_) => PublishActivityDialog(
        controller: widget.activitiesController,
        organizationId: org.id,
        initialActivity: initialActivity,
      ),
    );
  }

  Future<void> _openActivityDetail(ManagedActivity activity) async {
    widget.activitiesController.error = null;
    widget.activitiesController.info = null;
    await showDialog<void>(
      context: context,
      builder: (_) => OrganizerActivityDetailDialog(
        controller: widget.activitiesController,
        activity: activity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.organizationController,
        widget.activitiesController,
      ]),
      builder: (context, _) {
        final orgCtrl = widget.organizationController;
        final actCtrl = widget.activitiesController;

        if (orgCtrl.loading) {
          return const Center(child: CircularProgressIndicator());
        }

        final org = orgCtrl.organization;
        if (org == null || _editingOrg) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (org != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => setState(() => _editingOrg = false),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Retour aux activités'),
                        ),
                      ),
                    OrganizationFormCard(
                      controller: orgCtrl,
                      onSaved: (_) {
                        setState(() => _editingOrg = false);
                        _syncActivities();
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 16,
                        runSpacing: 12,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                org.name,
                                style: theme.textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${org.type.label} | ${org.address}',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () =>
                                    setState(() => _editingOrg = true),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Modifier ma structure'),
                              ),
                              FilledButton.icon(
                                onPressed: () => _openPublishDialog(org),
                                icon: const Icon(Icons.add),
                                label: const Text('Publier une activité'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (actCtrl.info != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          actCtrl.info!,
                          style: TextStyle(color: theme.colorScheme.primary),
                        ),
                      ),
                    ),
                  if (actCtrl.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          actCtrl.error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text('Mes activités', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (actCtrl.loadingOrganizer)
                    const Center(child: CircularProgressIndicator())
                  else if (actCtrl.organizationActivities.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            const Text(
                              'Aucune activité publiée pour le moment.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => _openPublishDialog(org),
                              child: const Text('Publier ma première activité'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...actCtrl.organizationActivities.map(
                      (activity) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(16),
                            title: Text(
                              activity.title,
                              style: theme.textTheme.titleMedium,
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${activity.theme} | ${formatActivitySlot(activity.startsAt, activity.endsAt)}',
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${activity.location} | ${activity.registeredCount}/${activity.capacity} inscrits | ${activity.photos.length} photo(s)',
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if (activity.stepFree)
                                        const Chip(
                                          label: Text('Plain-pied, sans marche'),
                                        ),
                                      if (activity.companionWelcome)
                                        const Chip(
                                          label: Text('Accompagnant bienvenu'),
                                        ),
                                      if (activity.isCancelled)
                                        Chip(
                                          backgroundColor:
                                              theme.colorScheme.errorContainer,
                                          label: Text(
                                            'Annulée',
                                            style: TextStyle(
                                              color: theme
                                                  .colorScheme.onErrorContainer,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            trailing: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                OutlinedButton(
                                  onPressed: () =>
                                      _openActivityDetail(activity),
                                  child: const Text('Inscrits et photos'),
                                ),
                                IconButton(
                                  tooltip: "Modifier l'activité",
                                  onPressed: actCtrl.busy
                                      ? null
                                      : () => _openPublishDialog(
                                            org,
                                            initialActivity: activity,
                                          ),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                if (!activity.isCancelled)
                                  IconButton(
                                    tooltip: "Annuler l'activité",
                                    onPressed: actCtrl.busy
                                        ? null
                                        : () => actCtrl.cancelActivity(
                                              activity.id,
                                            ),
                                    icon: const Icon(Icons.event_busy_outlined),
                                  ),
                                IconButton(
                                  tooltip: 'Supprimer',
                                  onPressed: actCtrl.busy
                                      ? null
                                      : () => actCtrl.deleteActivity(
                                            activity.id,
                                          ),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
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
