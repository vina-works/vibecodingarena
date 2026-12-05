import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/task.dart';
import '../domain/usecases/list_tasks.dart';
import 'task_labels.dart';

/// Écran Planning : les tâches de la personne aidée, la plus proche échéance en haut.
class TasksPage extends StatefulWidget {
  const TasksPage({super.key, required this.careRecipientId, required this.listTasks});

  /// La personne aidée choisie dans l'onglet Cercle, null tant qu'aucune ne l'est.
  final String? careRecipientId;

  final ListTasks listTasks;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  /// Null pendant le chargement.
  Result<List<Task>>? _result;

  /// Numéro du dernier chargement lancé. Une réponse plus ancienne arrive
  /// parfois après : on l'ignore pour ne pas montrer le planning d'un autre proche.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(TasksPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // L'onglet reste monté (IndexedStack) : changer de proche doit recharger.
    if (oldWidget.careRecipientId != widget.careRecipientId) {
      _result = null;
      _fetch();
    }
  }

  void _retry() {
    setState(() => _result = null);
    _fetch();
  }

  Future<void> _fetch() async {
    final request = ++_request;
    final id = widget.careRecipientId;
    final result = id == null
        ? const Result<List<Task>>.err(
            AppError(AppErrorCode.validation, "Choisis d'abord un proche dans l'onglet Cercle."),
          )
        : await widget.listTasks(careRecipientId: id);
    if (!mounted || request != _request) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Chargement du planning'),
      );
    }
    return result.when(
      ok: (tasks) => tasks.isEmpty
          ? const _Message(text: "Aucune tâche n'est prévue pour ce proche.")
          : ListView.separated(
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => _TaskTile(task: tasks[i]),
            ),
      err: (error) => _Message(
        text: error.message,
        liveRegion: true,
        action: TextButton(onPressed: _retry, child: const Text('Réessayer')),
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(task.title),
      subtitle: Text('${taskTypeLabel(task.type)}, ${dueAtLabel(task.dueAt)}'),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.liveRegion = false, this.action});

  final String text;
  final bool liveRegion;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: liveRegion,
              child: Text(text, textAlign: TextAlign.center),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}
