import 'package:flutter/material.dart';

import 'activities_controller.dart';
import 'date_format.dart';

/// Boîte de dialogue pour publier une activité depuis l'espace structure.
class PublishActivityDialog extends StatefulWidget {
  const PublishActivityDialog({
    super.key,
    required this.controller,
    required this.organizationId,
  });

  final ActivitiesController controller;
  final String organizationId;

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

  @override
  void initState() {
    super.initState();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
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
    final capacity = int.tryParse(_capacityCtrl.text.trim()) ?? 0;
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

    final ok = await widget.controller.createActivity(
      organizationId: widget.organizationId,
      title: _titleCtrl.text,
      description: _descriptionCtrl.text,
      startsAt: startsAt,
      endsAt: endsAt,
      location: _locationCtrl.text,
      capacity: capacity,
      theme: _theme,
    );

    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return AlertDialog(
          title: const Text('Publier une activité'),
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
                    items: activityThemes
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
                      labelText: 'Nombre de places',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _descriptionCtrl,
                    enabled: !ctrl.busy,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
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
              onPressed: ctrl.busy ? null : _submit,
              child: Text(ctrl.busy ? 'Publication...' : 'Publier'),
            ),
          ],
        );
      },
    );
  }
}
