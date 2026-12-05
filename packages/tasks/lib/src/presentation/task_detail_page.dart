import 'package:flutter/material.dart';

import '../domain/entities/task.dart';
import 'task_labels.dart';

/// Détail d'une tâche du planning, en lecture seule.
///
/// Il s'affiche à partir de la tâche déjà chargée par le planning : pas de
/// requête de plus. Le retour (flèche ou geste) ramène au planning tel qu'il était.
class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({super.key, required this.task, required this.currentUserId});

  final Task task;

  /// Profil connecté, pour écrire « Toi » quand c'est lui le responsable.
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    final dueAt = task.dueAt;
    final note = task.note.trim();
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
            value: assigneeLabel(task, currentUserId: currentUserId),
          ),
          _Field(label: 'Statut', value: taskStatusLabel(task.status)),
          if (task.type == TaskType.depense)
            _Field(label: 'Montant', value: amountLabel(task.amount)),
          _Field(label: 'Note', value: note.isEmpty ? 'Aucune note' : note),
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
