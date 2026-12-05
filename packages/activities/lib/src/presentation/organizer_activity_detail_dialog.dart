import 'package:flutter/material.dart';

import '../domain/entities/activity.dart';
import '../domain/entities/registration.dart';
import 'activities_controller.dart';
import 'date_format.dart';

/// Détail d'une activité côté structure : liste des inscrits et photos partagées.
class OrganizerActivityDetailDialog extends StatefulWidget {
  const OrganizerActivityDetailDialog({
    super.key,
    required this.controller,
    required this.activity,
  });

  final ActivitiesController controller;
  final Activity activity;

  @override
  State<OrganizerActivityDetailDialog> createState() =>
      _OrganizerActivityDetailDialogState();
}

class _OrganizerActivityDetailDialogState
    extends State<OrganizerActivityDetailDialog> {
  final _photoUrlCtrl = TextEditingController();
  late Activity _activity;
  List<Registration> _registrations = const [];
  bool _loadingRegs = true;

  @override
  void initState() {
    super.initState();
    _activity = widget.activity;
    _fetchRegistrations();
  }

  @override
  void dispose() {
    _photoUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchRegistrations() async {
    setState(() => _loadingRegs = true);
    final items =
        await widget.controller.loadActivityRegistrations(_activity.id);
    if (mounted) {
      setState(() {
        _registrations = items;
        _loadingRegs = false;
      });
    }
  }

  Future<void> _addPhoto() async {
    final updated = await widget.controller.addActivityPhoto(
      activityId: _activity.id,
      photoUrl: _photoUrlCtrl.text,
    );
    if (updated != null && mounted) {
      setState(() {
        _activity = updated;
        _photoUrlCtrl.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 2,
      child: AlertDialog(
        title: Text(_activity.title),
        content: SizedBox(
          width: 520,
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${formatActivitySlot(_activity.startsAt, _activity.endsAt)} | ${_activity.location}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              const TabBar(
                tabs: [
                  Tab(text: 'Inscrits'),
                  Tab(text: 'Photos'),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: TabBarView(
                  children: [
                    _buildRegistrationsTab(theme),
                    _buildPhotosTab(theme),
                  ],
                ),
              ),
            ],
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

  Widget _buildRegistrationsTab(ThemeData theme) {
    if (_loadingRegs) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_registrations.isEmpty) {
      return const Center(
        child: Text(
          'Aucun inscrit pour le moment. Les propositions des familles apparaîtront ici.',
          textAlign: TextAlign.center,
        ),
      );
    }
    return ListView.separated(
      itemCount: _registrations.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final reg = _registrations[index];
        final (bg, fg) = switch (reg.status) {
          RegistrationStatus.acceptee => (
              Colors.green.shade100,
              Colors.green.shade900,
            ),
          RegistrationStatus.proposee => (
              Colors.amber.shade100,
              Colors.amber.shade900,
            ),
          RegistrationStatus.refusee => (
              Colors.grey.shade200,
              Colors.grey.shade800,
            ),
        };
        return ListTile(
          title: Text(reg.careRecipientName),
          subtitle: Text('Inscrit le ${formatDate(reg.createdAt)}'),
          trailing: Chip(
            backgroundColor: bg,
            label: Text(
              reg.status.label,
              style: TextStyle(color: fg, fontSize: 12),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPhotosTab(ThemeData theme) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _photoUrlCtrl,
                    enabled: !ctrl.busy,
                    decoration: const InputDecoration(
                      labelText: 'Adresse URL de la photo',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: ctrl.busy ? null : _addPhoto,
                  child: const Text('Ajouter'),
                ),
              ],
            ),
            if (ctrl.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    ctrl.error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ),
            if (ctrl.info != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    ctrl.info!,
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: _activity.photos.isEmpty
                  ? const Center(
                      child: Text(
                        'Aucune photo publiée. Ajoute un lien vers une photo accessible aux participants.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.separated(
                      itemCount: _activity.photos.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final url = _activity.photos[index];
                        return ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.network(
                              url,
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.broken_image_outlined,
                              ),
                            ),
                          ),
                          title: Text(
                            'Photo ${index + 1}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          subtitle: Text(
                            url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
