import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/task.dart';
import '../domain/usecases/complete_task.dart';
import '../domain/usecases/take_task.dart';
import 'task_labels.dart';

/// Détail d'une tâche du planning, avec « Je m'en occupe » et « Fait ».
///
/// Il s'affiche à partir de la tâche déjà chargée par le planning : pas de
/// requête de plus à l'ouverture. Sans [takeTask] ni [completeTask], il reste
/// en lecture seule.
class TaskDetailPage extends StatefulWidget {
  const TaskDetailPage({
    super.key,
    required this.task,
    required this.currentUserId,
    this.takeTask,
    this.completeTask,
    this.onTaskChanged,
  });

  final Task task;

  /// Profil connecté, pour écrire « Toi » quand c'est lui le responsable.
  final String? currentUserId;

  final TakeTask? takeTask;
  final CompleteTask? completeTask;

  /// Appelé avec la tâche enregistrée après chaque action réussie, pour que
  /// le planning se mette à jour au retour (flèche ou geste).
  final ValueChanged<Task>? onTaskChanged;

  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  late Task _task = widget.task;
  final _note = TextEditingController();
  bool _sending = false;
  String? _error;

  bool get _canTake =>
      widget.takeTask != null && _task.assignedTo == null && _task.status != TaskStatus.fait;

  bool get _canComplete => widget.completeTask != null && _task.status != TaskStatus.fait;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _take() => _run(widget.takeTask!(_task), "C'est noté, tu t'en occupes.");

  /// La note se demande dans une fenêtre : « Annuler » ne touche pas à la tâche.
  Future<void> _complete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Marquer la tâche faite'),
        content: TextField(
          controller: _note,
          autofocus: true,
          maxLines: 4,
          minLines: 1,
          decoration: const InputDecoration(labelText: 'Note (facultative)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(widget.completeTask!(_task, note: _note.text), 'Tâche marquée faite.');
  }

  Future<void> _run(Future<Result<Task>> action, String success) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final res = await action;
    if (!mounted) return;
    setState(() => _sending = false);
    res.when(
      ok: (updated) {
        setState(() => _task = updated);
        widget.onTaskChanged?.call(updated);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
      },
      err: (error) => setState(() => _error = error.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    final dueAt = task.dueAt;
    final note = task.note.trim();
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: const Text('Détail de la tâche')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Semantics(
              header: true,
              child: Text(task.title, style: Theme.of(context).textTheme.headlineSmall),
            ),
          ),
          _Field(label: 'Type', value: taskTypeLabel(task.type)),
          _Field(
            label: 'Échéance',
            value: dueAt == null ? "Pas d'échéance" : _capitalized(dueAtLabel(dueAt)),
          ),
          _Field(
            label: 'Responsable',
            value: assigneeLabel(task, currentUserId: widget.currentUserId),
          ),
          _Field(label: 'Statut', value: taskStatusLabel(task.status)),
          if (task.type == TaskType.depense)
            _Field(label: 'Montant', value: amountLabel(task.amount)),
          _Field(label: 'Note', value: note.isEmpty ? 'Aucune note' : note),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ),
          if (_canTake || _canComplete)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (_canTake)
                    FilledButton(
                      onPressed: _sending ? null : _take,
                      child: const Text("Je m'en occupe"),
                    ),
                  if (_canComplete)
                    OutlinedButton(
                      onPressed: _sending ? null : _complete,
                      child: const Text('Fait'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// « le 9 décembre » devient « Le 9 décembre » : le libellé du planning sert de valeur seule.
String _capitalized(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(title: Text(label), subtitle: Text(value));
}
