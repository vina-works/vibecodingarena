import 'package:flutter/material.dart';
import 'package:vca_dictation/vca_dictation.dart';

import '../domain/entities/managed_activity.dart';
import '../domain/usecases/ocr_activity_parser.dart';
import 'activities_controller.dart';
import 'date_format.dart';

/// Boîte de dialogue pour publier ou modifier une activité depuis l'espace structure.
class PublishActivityDialog extends StatefulWidget {
  const PublishActivityDialog({
    super.key,
    required this.controller,
    required this.organizationId,
    this.initialActivity,
    this.initialDraft,
    this.dictationController,
  });

  final ActivitiesController controller;
  final String organizationId;
  final ManagedActivity? initialActivity;
  final OcrActivityDraft? initialDraft;
  final TextDictationController? dictationController;

  @override
  State<PublishActivityDialog> createState() => _PublishActivityDialogState();
}

class _PublishActivityDialogState extends State<PublishActivityDialog> {
  final _titleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _capacityCtrl = TextEditingController(text: '12');

  String _theme = activityThemes.first;
  late DateTime _date;
  TimeOfDay _startTime = const TimeOfDay(hour: 14, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 16, minute: 0);
  bool _stepFree = false;
  bool _companionWelcome = true;

  bool get _isEditing => widget.initialActivity != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialActivity;
    if (initial != null) {
      _titleCtrl.text = initial.title;
      _descriptionCtrl.text = initial.description;
      _locationCtrl.text = initial.location;
      _capacityCtrl.text = initial.capacity?.toString() ?? '';
      _theme = initial.theme.trim().isNotEmpty
          ? initial.theme
          : activityThemes.first;
      _date = DateTime(
        initial.startsAt.year,
        initial.startsAt.month,
        initial.startsAt.day,
      );
      _startTime = TimeOfDay.fromDateTime(initial.startsAt);
      _endTime = TimeOfDay.fromDateTime(initial.endsAt);
      _stepFree = initial.stepFree;
      _companionWelcome = initial.companionWelcome;
    } else if (widget.initialDraft != null) {
      final draft = widget.initialDraft!;
      _titleCtrl.text = draft.title;
      _descriptionCtrl.text = draft.description;
      _locationCtrl.text = draft.location;
      if (draft.capacity != null && draft.capacity! > 0) {
        _capacityCtrl.text = '${draft.capacity}';
      }
      if (draft.theme != null && activityThemes.contains(draft.theme)) {
        _theme = draft.theme!;
      }
      if (draft.startsAt != null) {
        final s = draft.startsAt!;
        _date = DateTime(s.year, s.month, s.day);
        _startTime = TimeOfDay.fromDateTime(s);
        final e = draft.endsAt ?? s.add(const Duration(hours: 2));
        _endTime = TimeOfDay.fromDateTime(e);
      } else {
        final tomorrow = DateTime.now().add(const Duration(days: 1));
        _date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
      }
    } else {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      _date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descriptionCtrl.dispose();
    _locationCtrl.dispose();
    _capacityCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _submit() async {
    final rawCapacity = _capacityCtrl.text.trim();
    final int? capacity =
        rawCapacity.isEmpty ? null : (int.tryParse(rawCapacity) ?? 0);
    final startsAt = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endsAt = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _endTime.hour,
      _endTime.minute,
    );

    final bool ok;
    if (_isEditing) {
      ok = await widget.controller.updateActivity(
        activityId: widget.initialActivity!.id,
        title: _titleCtrl.text,
        description: _descriptionCtrl.text,
        startsAt: startsAt,
        endsAt: endsAt,
        location: _locationCtrl.text,
        capacity: capacity,
        theme: _theme,
        stepFree: _stepFree,
        companionWelcome: _companionWelcome,
      );
    } else {
      ok = await widget.controller.createActivity(
        organizationId: widget.organizationId,
        title: _titleCtrl.text,
        description: _descriptionCtrl.text,
        startsAt: startsAt,
        endsAt: endsAt,
        location: _locationCtrl.text,
        capacity: capacity,
        theme: _theme,
        stepFree: _stepFree,
        companionWelcome: _companionWelcome,
      );
    }

    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        if (widget.dictationController != null) widget.dictationController!,
      ]),
      builder: (context, _) {
        final ctrl = widget.controller;
        final dictating = widget.dictationController?.isActive ?? false;
        return AlertDialog(
          title: Text(
            _isEditing ? "Modifier l'activité" : 'Publier une activité',
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _titleCtrl,
                    enabled: !ctrl.busy,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: "Titre de l'activité",
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _theme,
                    decoration: const InputDecoration(
                      labelText: 'Thème',
                      border: OutlineInputBorder(),
                    ),
                    items: (activityThemes.contains(_theme)
                            ? activityThemes
                            : [_theme, ...activityThemes])
                        .map(
                          (t) => DropdownMenuItem(value: t, child: Text(t)),
                        )
                        .toList(),
                    onChanged: ctrl.busy
                        ? null
                        : (v) {
                            if (v != null) setState(() => _theme = v);
                          },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: ctrl.busy ? null : _pickDate,
                        icon: const Icon(Icons.calendar_today, size: 18),
                        label: Text('Date : ${formatDate(_date)}'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            ctrl.busy ? null : () => _pickTime(isStart: true),
                        icon: const Icon(Icons.schedule, size: 18),
                        label: Text(
                          'Début : ${_startTime.hour.toString().padLeft(2, '0')}h${_startTime.minute.toString().padLeft(2, '0')}',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            ctrl.busy ? null : () => _pickTime(isStart: false),
                        icon: const Icon(Icons.schedule_outlined, size: 18),
                        label: Text(
                          'Fin : ${_endTime.hour.toString().padLeft(2, '0')}h${_endTime.minute.toString().padLeft(2, '0')}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _locationCtrl,
                    enabled: !ctrl.busy,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Lieu',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _capacityCtrl,
                    enabled: !ctrl.busy,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de places (optionnel)',
                      hintText: 'Laisser vide si non communiqué',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _descriptionCtrl,
                    enabled: !ctrl.busy && !dictating,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (widget.dictationController != null) ...[
                    const SizedBox(height: 8),
                    TextDictationBar(
                      controller: widget.dictationController!,
                      targetController: _descriptionCtrl,
                      enabled: !ctrl.busy,
                      startLabel: 'Dicter la description',
                    ),
                  ],
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _stepFree,
                    onChanged: ctrl.busy
                        ? null
                        : (v) => setState(() => _stepFree = v ?? false),
                    title: const Text('Plain-pied, sans marche'),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _companionWelcome,
                    onChanged: ctrl.busy
                        ? null
                        : (v) => setState(() => _companionWelcome = v ?? true),
                    title: const Text('Accompagnant bienvenu'),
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
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  ctrl.busy ? null : () => Navigator.of(context).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: (ctrl.busy || dictating) ? null : _submit,
              child: Text(
                ctrl.busy
                    ? 'Enregistrement...'
                    : (_isEditing ? 'Enregistrer' : 'Publier'),
              ),
            ),
          ],
        );
      },
    );
  }
}
