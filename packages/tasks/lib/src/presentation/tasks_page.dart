import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/task.dart';
import '../domain/usecases/complete_task.dart';
import '../domain/usecases/create_task.dart';
import '../domain/usecases/list_payers.dart';
import '../domain/usecases/list_tasks.dart';
import '../domain/usecases/list_tasks_of_type.dart';
import '../domain/usecases/take_task.dart';
import 'create_task_page.dart';
import 'task_detail_page.dart';
import 'task_labels.dart';
import 'task_status_badge.dart';

/// Les deux vues de l'écran : tout le planning, ou seulement les dépenses.
enum _View { planning, expenses }

/// Écran Planning : les tâches de la personne aidée, la plus proche échéance en haut.
/// La vue Dépenses ne montre que les tâches de type `depense`, avec montant et statut.
class TasksPage extends StatefulWidget {
  const TasksPage({
    super.key,
    required this.careRecipientId,
    required this.listTasks,
    required this.listTasksOfType,
    this.currentUserId,
    this.takeTask,
    this.completeTask,
    this.listPayers,
    this.createTask,
  });

  /// La personne aidée choisie dans l'onglet Cercle, null tant qu'aucune ne l'est.
  final String? careRecipientId;

  final ListTasks listTasks;
  final ListTasksOfType listTasksOfType;

  /// Profil connecté, lu au moment d'ouvrir un détail. Null hors connexion.
  final String? Function()? currentUserId;

  /// Actions du détail. Sans elles, le détail reste en lecture seule.
  final TakeTask? takeTask;
  final CompleteTask? completeTask;

  /// Payeurs à proposer quand une dépense est marquée faite. Sans lui, le
  /// profil connecté est le payeur, sans choix.
  final ListPayers? listPayers;

  /// « Ajouter une tâche ». Sans lui, le planning n'affiche pas le bouton.
  final CreateTask? createTask;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  _View _view = _View.planning;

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

  void _select(_View view) {
    if (view == _view) return;
    setState(() {
      _view = view;
      _result = null;
    });
    _fetch();
  }

  Future<void> _fetch() async {
    final request = ++_request;
    final id = widget.careRecipientId;
    final result = id == null
        ? const Result<List<Task>>.err(noCareRecipientError)
        : await switch (_view) {
            _View.planning => widget.listTasks(careRecipientId: id),
            _View.expenses => widget.listTasksOfType(careRecipientId: id, type: TaskType.depense),
          };
    if (!mounted || request != _request) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SegmentedButton<_View>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _View.planning, label: Text('Planning')),
              ButtonSegment(value: _View.expenses, label: Text('Dépenses')),
            ],
            selected: {_view},
            onSelectionChanged: (selection) => _select(selection.single),
          ),
        ),
        if (_view == _View.planning && widget.createTask != null && widget.careRecipientId != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _openCreate,
                icon: const Icon(Icons.add),
                label: const Text('Ajouter une tâche'),
              ),
            ),
          ),
        Expanded(child: _content()),
      ],
    );
  }

  Widget _content() {
    final result = _result;
    final expenses = _view == _View.expenses;
    if (result == null) {
      return Center(
        child: CircularProgressIndicator(
          semanticsLabel: expenses ? 'Chargement des dépenses' : 'Chargement du planning',
        ),
      );
    }
    return result.when(
      ok: (tasks) => tasks.isEmpty
          ? _Message(
              text: expenses
                  ? "Aucune dépense n'est prévue pour ce proche."
                  : "Aucune tâche n'est prévue pour ce proche.",
            )
          : ListView.separated(
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => expenses ? _expenseTile(tasks[i]) : _taskTile(tasks[i]),
            ),
      err: (error) => _Message(
        text: error.message,
        liveRegion: true,
        action: TextButton(onPressed: _retry, child: const Text('Réessayer')),
      ),
    );
  }

  Widget _taskTile(Task task) => ListTile(
        title: Text(task.title),
        // La pastille passe sous le sous-titre, pas en `trailing` : avec un texte
        // agrandi, elle mangerait toute la largeur de la ligne.
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${taskTypeLabel(task.type)}, ${dueAtLabel(task.dueAt)}'),
            const SizedBox(height: 6),
            TaskStatusBadge(indication: task.statusIndication),
          ],
        ),
        onTap: () => _openDetail(task),
      );

  Widget _expenseTile(Task task) => ListTile(
        title: Text(task.title),
        subtitle: Text('Statut : ${taskStatusLabel(task.status)}'),
        trailing: Text(amountLabel(task.amount)),
        onTap: () => _openDetail(task),
      );

  /// Le détail se pose par-dessus le planning sans le démonter : au retour,
  /// la liste garde sa position de défilement et rien ne se recharge.
  void _openDetail(Task task) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TaskDetailPage(
          task: task,
          currentUserId: widget.currentUserId?.call(),
          takeTask: widget.takeTask,
          completeTask: widget.completeTask,
          listPayers: widget.listPayers,
          onTaskChanged: _replace,
        ),
      ),
    );
  }

  /// Au retour du formulaire, le planning se recharge : la nouvelle tâche s'y
  /// range par échéance, comme la base l'a enregistrée.
  Future<void> _openCreate() async {
    final created = await Navigator.of(context).push<Task>(
      MaterialPageRoute(
        builder: (_) => CreateTaskPage(
          careRecipientId: widget.careRecipientId!,
          createTask: widget.createTask!,
        ),
      ),
    );
    if (created == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Tâche ajoutée.')));
    _retry();
  }

  /// Une action du détail remplace la ligne sur place : au retour, le planning
  /// montre le nouveau statut sans se recharger.
  void _replace(Task updated) {
    if (_result case Ok(:final value)) {
      setState(() => _result = Result.ok([for (final t in value) t.id == updated.id ? updated : t]));
    }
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
