import 'package:flutter/material.dart';
import 'package:vca_dictation/vca_dictation.dart';

import '../domain/entities/managed_activity.dart';
import '../domain/entities/registration_record.dart';
import 'activities_controller.dart';
import 'activity_photo_image.dart';
import 'date_format.dart';
import 'photo_picker.dart';

/// Détail d'une activité côté structure : liste des inscrits et photos partagées.
class OrganizerActivityDetailDialog extends StatefulWidget {
  const OrganizerActivityDetailDialog({
    super.key,
    required this.controller,
    required this.activity,
    this.dictationController,
  });

  final ActivitiesController controller;
  final ManagedActivity activity;
  final TextDictationController? dictationController;

  @override
  State<OrganizerActivityDetailDialog> createState() =>
      _OrganizerActivityDetailDialogState();
}

class _OrganizerActivityDetailDialogState
    extends State<OrganizerActivityDetailDialog> {
  final _photoUrlCtrl = TextEditingController();
  final _attendanceNoteCtrl = TextEditingController();
  late ManagedActivity _activity;
  List<RegistrationRecord> _registrations = const [];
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
    _attendanceNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _markAttendance(
    RegistrationRecord reg,
    AttendanceStatus attendance,
  ) async {
    final updated = await widget.controller.markAttendance(
      registrationId: reg.id,
      attendance: attendance,
      note: _attendanceNoteCtrl.text,
    );
    if (updated != null && mounted) {
      setState(() {
        _registrations = _registrations
            .map((item) => item.id == updated.id ? updated : item)
            .toList();
        _attendanceNoteCtrl.clear();
      });
    }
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

  Future<void> _uploadPhotoFromPc() async {
    final picked = await pickPhotoFromDevice();
    if (picked == null || !mounted) return;

    final updated = await widget.controller.uploadActivityPhoto(
      activityId: _activity.id,
      bytes: picked.bytes,
      fileName: picked.fileName,
      contentType: picked.contentType,
    );
    if (updated != null && mounted) {
      setState(() => _activity = updated);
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
              if (_activity.capacity == null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Places non communiquées',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (_activity.hasImportedDetails)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_activity.priceLabel != null)
                        Text(
                          'Tarif : ${_activity.priceLabel}',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (_activity.registrationUrl != null &&
                          _activity.registrationUrl!.isNotEmpty)
                        SelectableText(
                          'Inscription : ${_activity.registrationUrl}',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (_activity.sourceUrl != null &&
                          _activity.sourceUrl!.isNotEmpty)
                        SelectableText(
                          'Source : ${_activity.sourceUrl}',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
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
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        if (widget.dictationController != null) widget.dictationController!,
      ]),
      builder: (context, _) {
        final ctrl = widget.controller;
        final dictating = widget.dictationController?.isActive ?? false;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _attendanceNoteCtrl,
              enabled: !ctrl.busy && !dictating,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Mot aux familles (optionnel)',
                hintText: 'Ex. Très en forme aujourd\'hui !',
                counterText: '',
              ),
            ),
            if (widget.dictationController != null) ...[
              const SizedBox(height: 8),
              TextDictationBar(
                controller: widget.dictationController!,
                targetController: _attendanceNoteCtrl,
                enabled: !ctrl.busy,
                startLabel: 'Dicter un mot',
              ),
            ],
            if (ctrl.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  ctrl.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (ctrl.info != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  ctrl.info!,
                  style: TextStyle(color: theme.colorScheme.primary),
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: _registrations.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final reg = _registrations[index];
                  final cs = theme.colorScheme;
                  final (bg, fg) = switch (reg.status) {
                    RegistrationStatus.acceptee => (
                        cs.primaryContainer,
                        cs.onPrimaryContainer,
                      ),
                    RegistrationStatus.proposee => (
                        cs.tertiaryContainer,
                        cs.onTertiaryContainer,
                      ),
                    RegistrationStatus.refusee => (
                        cs.surfaceContainerHighest,
                        cs.onSurfaceVariant,
                      ),
                  };

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _PersonAvatar(
                              name: reg.careRecipientName,
                              photoUrl: reg.careRecipientPhotoUrl,
                              radius: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    reg.careRecipientName,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    'Inscrit le ${formatDate(reg.createdAt)}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              backgroundColor: bg,
                              label: Text(
                                reg.status.label,
                                style: TextStyle(color: fg, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        if (reg.attendance != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Chip(
                                  avatar: Icon(
                                    reg.attendance == AttendanceStatus.venu
                                        ? Icons.check_circle
                                        : Icons.cancel_outlined,
                                    size: 16,
                                  ),
                                  label: Text(reg.attendance!.label),
                                ),
                                if (reg.attendanceNote != null)
                                  Text(
                                    reg.attendanceNote!,
                                    style: theme.textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        if (reg.status != RegistrationStatus.refusee)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                reg.attendance == AttendanceStatus.venu
                                    ? FilledButton.icon(
                                        onPressed: ctrl.busy
                                            ? null
                                            : () => _markAttendance(
                                                  reg,
                                                  AttendanceStatus.venu,
                                                ),
                                        icon: const Icon(Icons.check, size: 18),
                                        label: const Text('Venu'),
                                      )
                                    : OutlinedButton.icon(
                                        onPressed: ctrl.busy
                                            ? null
                                            : () => _markAttendance(
                                                  reg,
                                                  AttendanceStatus.venu,
                                                ),
                                        icon: const Icon(Icons.check, size: 18),
                                        label: const Text('Venu'),
                                      ),
                                reg.attendance == AttendanceStatus.pasVenu
                                    ? FilledButton.icon(
                                        onPressed: ctrl.busy
                                            ? null
                                            : () => _markAttendance(
                                                  reg,
                                                  AttendanceStatus.pasVenu,
                                                ),
                                        icon: const Icon(Icons.close, size: 18),
                                        label: const Text('Pas venu'),
                                      )
                                    : OutlinedButton.icon(
                                        onPressed: ctrl.busy
                                            ? null
                                            : () => _markAttendance(
                                                  reg,
                                                  AttendanceStatus.pasVenu,
                                                ),
                                        icon: const Icon(Icons.close, size: 18),
                                        label: const Text('Pas venu'),
                                      ),
                              ],
                            ),
                          ),
                      ],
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

  Widget _buildPhotosTab(ThemeData theme) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: ctrl.busy ? null : _uploadPhotoFromPc,
                icon: const Icon(Icons.upload_file),
                label: Text(
                  ctrl.busy
                      ? 'Envoi en cours...'
                      : 'Choisir une image depuis le PC',
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _photoUrlCtrl,
                    enabled: !ctrl.busy,
                    decoration: const InputDecoration(
                      labelText: 'Ou coller une adresse URL',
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
                          leading: ActivityPhotoImage(
                            url: url,
                            width: 56,
                            height: 56,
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

class _PersonAvatar extends StatelessWidget {
  const _PersonAvatar({
    required this.name,
    this.photoUrl,
    this.radius = 18,
  });

  final String name;
  final String? photoUrl;
  final double radius;

  static String _initials(String raw) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final initials = _initials(name);
    final url = photoUrl?.trim();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        child: (url != null && url.isNotEmpty)
            ? ClipOval(
                child: Image.network(
                  url,
                  width: radius * 2,
                  height: radius * 2,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Text(
                    initials,
                    style: TextStyle(fontSize: radius * 0.78),
                  ),
                ),
              )
            : Text(
                initials,
                style: TextStyle(fontSize: radius * 0.78),
              ),
      ),
    );
  }
}
