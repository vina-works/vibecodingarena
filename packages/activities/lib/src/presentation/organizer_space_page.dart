import 'package:flutter/material.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_organizations/vca_organizations.dart';

import '../domain/entities/managed_activity.dart';
import '../domain/usecases/ocr_activity_parser.dart';
import 'activities_controller.dart';
import 'date_format.dart';
import 'import_csv_activities_dialog.dart';
import 'organizer_activity_detail_dialog.dart';
import 'photo_picker.dart';
import 'publish_activity_dialog.dart';

/// Espace association / mairie : inscription de structure, publication et suivi.
class OrganizerSpacePage extends StatefulWidget {
  const OrganizerSpacePage({
    super.key,
    required this.organizationController,
    required this.activitiesController,
    this.ocrController,
    this.pickOcrImage,
    this.dictationController,
  });

  final OrganizationController organizationController;
  final ActivitiesController activitiesController;
  final OcrController? ocrController;
  final Future<OcrImageInput?> Function()? pickOcrImage;
  final TextDictationController? dictationController;

  @override
  State<OrganizerSpacePage> createState() => _OrganizerSpacePageState();
}

enum _ActivityFilter { all, upcoming, past, cancelled }

class _OrganizerSpacePageState extends State<OrganizerSpacePage> {
  bool _editingOrg = false;
  String? _loadedOrgId;
  _ActivityFilter _filter = _ActivityFilter.all;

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
    OcrActivityDraft? initialDraft,
  }) async {
    widget.activitiesController.error = null;
    widget.activitiesController.info = null;
    await showDialog<bool>(
      context: context,
      builder: (_) => PublishActivityDialog(
        controller: widget.activitiesController,
        organizationId: org.id,
        initialActivity: initialActivity,
        initialDraft: initialDraft,
        dictationController: widget.dictationController,
      ),
    );
  }

  Future<OcrImageInput?> _defaultPickOcrImage() async {
    final photo = await pickPhotoFromDevice();
    if (photo == null) return null;
    return OcrImageInput(
      bytes: photo.bytes,
      fileName: photo.fileName,
      contentType: photo.contentType,
    );
  }

  Future<void> _openOcrImportDialog(Organization org) async {
    final ocrCtrl = widget.ocrController;
    if (ocrCtrl == null) return;
    final extracted = await showDialog<String>(
      context: context,
      builder: (_) => OcrScanDialog(
        controller: ocrCtrl,
        pickImage: widget.pickOcrImage ?? _defaultPickOcrImage,
      ),
    );
    if (extracted == null || !mounted) return;
    final draft = parseActivityFromOcrText(extracted);
    await _openPublishDialog(org, initialDraft: draft);
  }

  Future<void> _openActivityDetail(ManagedActivity activity) async {
    widget.activitiesController.error = null;
    widget.activitiesController.info = null;
    await showDialog<void>(
      context: context,
      builder: (_) => OrganizerActivityDetailDialog(
        controller: widget.activitiesController,
        activity: activity,
        dictationController: widget.dictationController,
      ),
    );
  }

  Future<void> _openCsvImportDialog(Organization org) async {
    widget.activitiesController.error = null;
    widget.activitiesController.info = null;
    await showDialog<bool>(
      context: context,
      builder: (_) => ImportCsvActivitiesDialog(
        controller: widget.activitiesController,
        organizationId: org.id,
      ),
    );
  }

  Future<void> _openTeamDialog() async {
    widget.organizationController.clearMessages();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Équipe de la structure'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: OrganizationTeamCard(
              controller: widget.organizationController,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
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
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${org.type.label} | ${org.address}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _openTeamDialog,
                                icon: const Icon(Icons.group_outlined),
                                label: const Text('Équipe'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    setState(() => _editingOrg = true),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Modifier ma structure'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _openCsvImportDialog(org),
                                icon: const Icon(Icons.table_view_outlined),
                                label: const Text('Importer CSV'),
                              ),
                              if (widget.ocrController != null)
                                OutlinedButton.icon(
                                  onPressed: () => _openOcrImportDialog(org),
                                  icon: const Icon(
                                    Icons.document_scanner_outlined,
                                  ),
                                  label: const Text(
                                    'Importer une affiche (OCR)',
                                  ),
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
                  if (!actCtrl.loadingOrganizer &&
                      actCtrl.organizationActivities.isNotEmpty) ...[
                    _buildDashboardSummary(
                      theme,
                      actCtrl.organizationActivities,
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text('Mes activités', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (actCtrl.loadingOrganizer)
                    const Center(child: CircularProgressIndicator())
                  else if (actCtrl.organizationActivities.isEmpty)
                    _EmptyState(
                      icon: Icons.event_available_outlined,
                      title: 'Aucune activité publiée pour le moment.',
                      message:
                          "Publie ta première activité : les familles la retrouvent dans leur catalogue d'activités.",
                      action: FilledButton.icon(
                        onPressed: () => _openPublishDialog(org),
                        icon: const Icon(Icons.add),
                        label: const Text('Publier ma première activité'),
                      ),
                    )
                  else
                    ..._buildFilteredList(
                      theme,
                      org,
                      actCtrl,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDashboardSummary(
    ThemeData theme,
    List<ManagedActivity> items,
  ) {
    final now = DateTime.now();
    final upcoming =
        items.where((a) => !a.isCancelled && !a.endsAt.isBefore(now)).toList();
    final past =
        items.where((a) => !a.isCancelled && a.endsAt.isBefore(now)).toList();
    final cancelled = items.where((a) => a.isCancelled).toList();

    final active = items.where((a) => !a.isCancelled).toList();
    final totalRegistered =
        active.fold<int>(0, (sum, a) => sum + a.registeredCount);
    // Le taux de remplissage ne porte que sur les activités dont on connaît les places.
    final sized = active.where((a) => a.capacity != null);
    final sizedRegistered =
        sized.fold<int>(0, (sum, a) => sum + a.registeredCount);
    final totalCapacity = sized.fold<int>(0, (sum, a) => sum + a.capacity!);
    final fillRatio = totalCapacity > 0
        ? (sizedRegistered / totalCapacity).clamp(0.0, 1.0)
        : 0.0;
    final fillPercent = (fillRatio * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tableau de bord', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _KpiPill(
                  label: 'À venir',
                  value: '${upcoming.length}',
                ),
                _KpiPill(
                  label: 'Passées',
                  value: '${past.length}',
                ),
                _KpiPill(
                  label: 'Annulées',
                  value: '${cancelled.length}',
                ),
                _KpiPill(
                  label: 'Inscrits cumulés',
                  value: totalCapacity > 0
                      ? '$totalRegistered ($sizedRegistered sur $totalCapacity places, $fillPercent %)'
                      : '$totalRegistered',
                ),
              ],
            ),
            if (totalCapacity > 0) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: fillRatio,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('Toutes (${items.length})'),
                  selected: _filter == _ActivityFilter.all,
                  onSelected: (_) =>
                      setState(() => _filter = _ActivityFilter.all),
                ),
                ChoiceChip(
                  label: Text('À venir (${upcoming.length})'),
                  selected: _filter == _ActivityFilter.upcoming,
                  onSelected: (_) =>
                      setState(() => _filter = _ActivityFilter.upcoming),
                ),
                ChoiceChip(
                  label: Text('Passées (${past.length})'),
                  selected: _filter == _ActivityFilter.past,
                  onSelected: (_) =>
                      setState(() => _filter = _ActivityFilter.past),
                ),
                ChoiceChip(
                  label: Text('Annulées (${cancelled.length})'),
                  selected: _filter == _ActivityFilter.cancelled,
                  onSelected: (_) =>
                      setState(() => _filter = _ActivityFilter.cancelled),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildFilteredList(
    ThemeData theme,
    Organization org,
    ActivitiesController actCtrl,
  ) {
    final now = DateTime.now();
    final filtered = actCtrl.organizationActivities.where((a) {
      return switch (_filter) {
        _ActivityFilter.all => true,
        _ActivityFilter.upcoming => !a.isCancelled && !a.endsAt.isBefore(now),
        _ActivityFilter.past => !a.isCancelled && a.endsAt.isBefore(now),
        _ActivityFilter.cancelled => a.isCancelled,
      };
    }).toList();

    if (filtered.isEmpty) {
      return const [
        _EmptyState(
          icon: Icons.filter_alt_off_outlined,
          title: 'Aucune activité dans ce filtre.',
          message: 'Choisis un autre filtre pour revoir tes activités.',
        ),
      ];
    }

    return filtered.map((activity) {
      final capacity = activity.capacity;
      final fillRatio = capacity != null && capacity > 0
          ? (activity.registeredCount / capacity).clamp(0.0, 1.0)
          : null;
      return Padding(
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
                    '${activity.location} | ${activity.photos.length} photo(s)',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activity.capacity == null
                        ? '${activity.registeredCount} inscrits'
                        : '${activity.registeredCount} inscrits sur ${activity.capacity}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (fillRatio != null) ...[
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: fillRatio,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (activity.capacity == null)
                        const Chip(
                          label: Text('Places non communiquées'),
                        ),
                      if (activity.priceLabel != null)
                        Chip(
                          label: Text(activity.priceLabel!),
                        ),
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
                          backgroundColor: theme.colorScheme.errorContainer,
                          label: Text(
                            'Annulée',
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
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
                  onPressed: () => _openActivityDetail(activity),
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
                        : () => actCtrl.cancelActivity(activity.id),
                    icon: const Icon(Icons.event_busy_outlined),
                  ),
                IconButton(
                  tooltip: 'Supprimer',
                  onPressed: actCtrl.busy
                      ? null
                      : () => actCtrl.deleteActivity(activity.id),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }
}

class _KpiPill extends StatelessWidget {
  const _KpiPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outline, width: 1.5),
      ),
      child: Text(
        '$label : $value',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Carte d'un état vide : une icône, ce qui se passe, et quoi faire ensuite.
class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
