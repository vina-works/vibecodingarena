import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/task.dart';
import '../domain/entities/task_week.dart';
import '../domain/usecases/complete_task.dart';
import '../domain/usecases/create_task.dart';
import '../domain/usecases/list_week_tasks.dart';
import '../domain/usecases/take_task.dart';
import 'create_task_page.dart';
import 'task_labels.dart';
import 'task_status_badge.dart';

/// Onglet Accueil de l'app Famille : la semaine de la personne aidée, ce que
/// personne n'a encore pris d'abord, pour qu'un membre s'en occupe d'un geste.
class WeekPage extends StatefulWidget {
  const WeekPage({
    super.key,
    required this.careRecipientId,
    required this.listWeekTasks,
    required this.takeTask,
    required this.currentUserId,
    this.now = DateTime.now,
    this.createTask,
    this.completeTask,
  });

  final String careRecipientId;
  final ListWeekTasks listWeekTasks;
  final TakeTask takeTask;

  /// Pour écrire « Toi » à la place de son propre pseudo.
  final String? Function() currentUserId;

  /// L'horloge, remplacée dans les tests.
  final DateTime Function() now;

  /// « J'ai payé » : une dépense ajoutée puis marquée faite, à son nom. Sans
  /// ces deux use cases, le bouton n'est pas proposé.
  final CreateTask? createTask;
  final CompleteTask? completeTask;

  @override
  State<WeekPage> createState() => _WeekPageState();
}

class _WeekPageState extends State<WeekPage> {
  Result<List<Task>>? _result;
  late DateTime _weekReference;
  int _loadVersion = 0;

  /// La tâche dont la prise en charge est en cours : son bouton attend.
  String? _taking;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WeekPage old) {
    super.didUpdateWidget(old);
    if (old.careRecipientId != widget.careRecipientId) {
      _taking = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.careRecipientId;
    final now = widget.now();
    final version = ++_loadVersion;
    setState(() {
      _weekReference = now;
      _result = null;
    });
    final result = await widget.listWeekTasks(careRecipientId: id, now: now);
    if (!mounted || version != _loadVersion) return;
    setState(() => _result = result);
  }

  Future<void> _take(Task task) async {
    if (_taking != null) return;
    final version = _loadVersion;
    setState(() => _taking = task.id);
    final result = await widget.takeTask(task);
    if (!mounted || version != _loadVersion) return;
    setState(() {
      _taking = null;
      if (result case Ok(value: final taken)) {
        _result = _result?.when(
          ok: (tasks) => Result.ok([for (final t in tasks) t.id == taken.id ? taken : t]),
          err: Result.err,
        );
      }
    });
    if (result case Err(:final error)) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(error.message)));
      // Refusée, la tâche a souvent été prise par un autre entre-temps : on relit la semaine.
      await _load();
    }
  }

  /// Option retenue par Terence : rien de nouveau en base, la dépense naît
  /// par l'ajout habituel puis passe en `fait`, payée par celui qui la saisit.
  Future<void> _openPaid(CreateTask createTask, CompleteTask completeTask) async {
    final id = widget.careRecipientId;
    final created = await Navigator.of(context).push<Task>(MaterialPageRoute(
      builder: (_) => CreateTaskPage(
          careRecipientId: id,
          createTask: createTask,
          initialType: TaskType.depense),
    ));
    if (created == null || !mounted) return;
    if (created.type != TaskType.depense) {
      if (id != widget.careRecipientId) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Tâche ajoutée au planning.')),
      );
      await _load();
      return;
    }
    final done = await completeTask(created);
    if (!mounted || id != widget.careRecipientId) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(done is Ok
          ? 'Dépense enregistrée.'
          : 'Dépense ajoutée au planning, mais pas encore marquée faite : ouvre-la dans Planning.'),
    ));
    // Restée à faire, elle peut tomber dans la semaine : on relit.
    if (done is Err) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Chargement de la semaine'),
      );
    }
    return result.when(
      ok: (tasks) => _content(TaskWeek.of(tasks, now: _weekReference)),
      err: (error) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(liveRegion: true, child: Text(error.message, textAlign: TextAlign.center)),
              TextButton(onPressed: _load, child: const Text('Réessayer')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(TaskWeek week) {
    final text = Theme.of(context).textTheme;
    final me = widget.currentUserId();
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Semantics(header: true, child: Text(title, style: text.titleMedium)),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Semantics(header: true, child: Text('Cette semaine', style: text.headlineSmall)),
        const SizedBox(height: 4),
        const Text('Les 7 jours qui viennent, pour tout le cercle.'),
        if ((widget.createTask, widget.completeTask) case (final create?, final complete?))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _openPaid(create, complete),
                icon: const Icon(Icons.euro),
                label: const Text("J'ai payé"),
              ),
            ),
          ),
        if (week.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text('Rien de prévu dans les 7 jours qui viennent.'),
          ),
        if (week.nobody.isNotEmpty) ...[
          section("Personne n'a encore pris (${week.nobody.length})"),
          for (final task in week.nobody)
            _TaskCard(
              task: task,
              action: FilledButton(
                onPressed: _taking == null ? () => _take(task) : null,
                child: Text("Je m'en occupe", semanticsLabel: "Je m'en occupe : ${task.title}"),
              ),
            ),
        ],
        if (week.waiting.isNotEmpty) ...[
          section('En attente (${week.waiting.length})'),
          for (final task in week.waiting)
            _TaskCard(task: task, action: const Text('Une réponse est attendue.')),
        ],
        if (week.takenCare.isNotEmpty) ...[
          section('Pris en charge (${week.takenCare.length})'),
          for (final task in week.takenCare)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${task.title}, ${assigneeLabel(task, currentUserId: me)}'),
              subtitle: Text(_dayLabel(task.dueAt!)),
            ),
        ],
      ],
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, required this.action});

  final Task task;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TaskStatusBadge(indication: task.statusIndication),
                Text(_dayLabel(task.dueAt!)),
              ],
            ),
            const SizedBox(height: 8),
            Text(task.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            action,
          ],
        ),
      ),
    );
  }
}

const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

/// Échéance courte, à l'heure locale, par exemple « jeu. 10, 10 h 00 » : la
/// semaine se lit sans mois ni année.
String _dayLabel(DateTime dueAt) {
  final local = dueAt.toLocal();
  final minutes = local.minute.toString().padLeft(2, '0');
  return '${_days[local.weekday - 1]} ${local.day}, ${local.hour} h $minutes';
}
