import 'package:flutter/material.dart';

import '../domain/entities/managed_activity.dart';
import 'activities_controller.dart';
import 'date_format.dart';

/// Boîte de dialogue pour proposer une activité à une personne aidée.
class ProposeActivityDialog extends StatefulWidget {
  const ProposeActivityDialog({
    super.key,
    required this.controller,
    required this.activity,
  });

  final ActivitiesController controller;
  final ManagedActivity activity;

  @override
  State<ProposeActivityDialog> createState() => _ProposeActivityDialogState();
}

class _ProposeActivityDialogState extends State<ProposeActivityDialog> {
  final _newNameCtrl = TextEditingController();
  String? _selectedCareRecipientId;
  bool _addingNew = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller.careRecipients.isNotEmpty) {
      _selectedCareRecipientId = widget.controller.careRecipients.first.id;
    } else {
      _addingNew = true;
    }
  }

  @override
  void dispose() {
    _newNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _addCareRecipient() async {
    final created = await widget.controller.createQuickCareRecipient(
      _newNameCtrl.text,
    );
    if (created != null && mounted) {
      setState(() {
        _selectedCareRecipientId = created.id;
        _addingNew = false;
        _newNameCtrl.clear();
      });
    }
  }

  Future<void> _submit() async {
    final id = _selectedCareRecipientId;
    if (id == null || id.isEmpty) return;

    final ok = await widget.controller.proposeActivity(
      activityId: widget.activity.id,
      careRecipientId: id,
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
        final recipients = ctrl.careRecipients;

        return AlertDialog(
          title: Text('Proposer : ${widget.activity.title}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    formatActivitySlot(
                      widget.activity.startsAt,
                      widget.activity.endsAt,
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      "L'activité est proposée à ton proche : elle n'est jamais imposée sans son accord.",
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (recipients.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: _selectedCareRecipientId,
                      decoration: const InputDecoration(
                        labelText: 'Personne aidée',
                        border: OutlineInputBorder(),
                      ),
                      items: recipients
                          .map(
                            (r) => DropdownMenuItem(
                              value: r.id,
                              child: Text(r.fullName),
                            ),
                          )
                          .toList(),
                      onChanged: ctrl.busy
                          ? null
                          : (value) {
                              setState(() => _selectedCareRecipientId = value);
                            },
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: ctrl.busy
                            ? null
                            : () => setState(() => _addingNew = !_addingNew),
                        icon: Icon(_addingNew ? Icons.close : Icons.person_add),
                        label: Text(
                          _addingNew
                              ? 'Annuler l\'ajout'
                              : 'Ajouter un autre proche',
                        ),
                      ),
                    ),
                  ],
                  if (_addingNew) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _newNameCtrl,
                      enabled: !ctrl.busy,
                      decoration: const InputDecoration(
                        labelText: 'Prénom et nom du proche',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: ctrl.busy ? null : _addCareRecipient,
                      child: const Text('Enregistrer ce proche'),
                    ),
                  ],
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
              onPressed: (ctrl.busy || _selectedCareRecipientId == null)
                  ? null
                  : _submit,
              child: Text(
                ctrl.busy ? 'Envoi...' : 'Envoyer la proposition',
              ),
            ),
          ],
        );
      },
    );
  }
}
