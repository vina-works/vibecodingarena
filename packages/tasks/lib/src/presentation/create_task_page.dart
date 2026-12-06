import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/task.dart';
import '../domain/usecases/create_task.dart';
import 'task_labels.dart';

/// Formulaire « Ajouter une tâche » : titre, type, échéance, note, et montant
/// pour une dépense. Il se ferme sur la tâche enregistrée ; en cas d'erreur,
/// il reste ouvert avec les champs saisis.
class CreateTaskPage extends StatefulWidget {
  const CreateTaskPage(
      {super.key, required this.careRecipientId, required this.createTask, this.initialType});

  final String careRecipientId;
  final CreateTask createTask;

  /// Le type déjà choisi à l'ouverture, par exemple Dépense pour « J'ai payé ».
  final TaskType? initialType;

  @override
  State<CreateTaskPage> createState() => _CreateTaskPageState();
}

class _CreateTaskPageState extends State<CreateTaskPage> {
  final _title = TextEditingController();
  final _note = TextEditingController();
  final _amount = TextEditingController();
  late TaskType? _type = widget.initialType;
  DateTime? _dueAt;
  bool _sending = false;
  String? _error;

  /// L'erreur parlait de la saisie d'avant : on la retire dès qu'on retape.
  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _amount.dispose();
    super.dispose();
  }

  /// La date puis l'heure : annuler l'une ou l'autre garde l'échéance d'avant.
  Future<void> _pickDueAt() async {
    final initial = _dueAt ?? DateTime.now();
    final date = await showDatePicker(
        context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null || !mounted) return;
    setState(() => _dueAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _submit() async {
    double? amount;
    if (_type == TaskType.depense) {
      switch (parseAmount(_amount.text)) {
        case Ok(:final value):
          amount = value;
        case Err(:final error):
          setState(() => _error = error.message);
          return;
      }
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final res = await widget.createTask(careRecipientId: widget.careRecipientId, title: _title.text,
        type: _type, dueAt: _dueAt, note: _note.text, amount: amount);
    if (!mounted) return;
    res.when(
      ok: (task) => Navigator.of(context).pop(task),
      err: (error) => setState(() {
        _sending = false;
        _error = error.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dueAt = _dueAt;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter une tâche')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            TextField(
              controller: _title,
              maxLength: maxTitleLength,
              onChanged: (_) => _clearError(),
              decoration: const InputDecoration(labelText: 'Titre'),
            ),
            DropdownButtonFormField<TaskType>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final type in TaskType.values)
                  DropdownMenuItem(value: type, child: Text(taskTypeLabel(type))),
              ],
              onChanged: _sending
                  ? null
                  : (type) => setState(() {
                        _type = type;
                        _error = null;
                      }),
            ),
            if (_type == TaskType.depense)
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => _clearError(),
                decoration: const InputDecoration(
                    labelText: 'Montant en euros', helperText: 'Facultatif, par exemple 12,50'),
              ),
            Text('Échéance : ${dueAtLabel(dueAt)}'),
            Wrap(spacing: 8, children: [
              TextButton(
                onPressed: _sending ? null : _pickDueAt,
                child: Text(dueAt == null ? 'Choisir une échéance' : "Changer l'échéance"),
              ),
              if (dueAt != null)
                TextButton(
                  onPressed: _sending ? null : () => setState(() => _dueAt = null),
                  child: const Text("Retirer l'échéance"),
                ),
            ]),
            TextField(
              controller: _note,
              onChanged: (_) => _clearError(),
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'Note', helperText: 'Facultative'),
            ),
            if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            FilledButton(
              onPressed: _sending ? null : _submit,
              child: Text(_sending ? 'Ajout en cours' : 'Ajouter'),
            ),
          ],
        ),
      ),
    );
  }
}
