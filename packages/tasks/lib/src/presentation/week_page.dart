import 'package:flutter/material.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/task.dart';
import '../domain/entities/task_week.dart';
import '../domain/usecases/complete_task.dart';
import '../domain/usecases/create_task.dart';
import '../domain/usecases/list_week_tasks.dart';
import '../domain/usecases/take_task.dart';
import 'create_task_page.dart';
import 'task_labels.dart';
import 'week_status_chip.dart';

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
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final me = widget.currentUserId();
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Semantics(
        header: true,
        child: Text(title, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (week.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text('Rien de prévu dans les 7 jours qui viennent.'),
          ),
        if (week.nobody.isNotEmpty) ...[
          section("Personne n'a encore pris (${week.nobody.length})"),
          for (final (index, task) in week.nobody.indexed)
            _TaskCard(
              task: task,
              action: _takeButton(task, engagement: index == 0),
            ),
        ],
        if (week.waiting.isNotEmpty) ...[
          section('En attente (${week.waiting.length})'),
          for (final task in week.waiting)
            _TaskCard(
              task: task,
              action: Text(
                'Une réponse est attendue.',
                style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
        ],
        if (week.takenCare.isNotEmpty) ...[
          section('Pris en charge'),
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  for (final (index, task) in week.takenCare.indexed) ...[
                    if (index > 0) Divider(height: 2, thickness: 2, color: scheme.outlineVariant),
                    _TakenRow(
                      task: task,
                      assignee: assigneeLabel(task, currentUserId: me),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if ((widget.createTask, widget.completeTask) case (final create?, final complete?))
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => _openPaid(create, complete),
              child: const Text("J'ai payé"),
            ),
          ),
      ],
    );
  }

  /// La maquette ne garde qu'un bouton d'engagement par écran, couleur action :
  /// le premier « Je m'en occupe ». Les suivants restent secondaires.
  Widget _takeButton(Task task, {required bool engagement}) {
    final scheme = Theme.of(context).colorScheme;
    final onPressed = _taking == null ? () => _take(task) : null;
    final label = Text("Je m'en occupe", semanticsLabel: "Je m'en occupe : ${task.title}");
    return SizedBox(
      width: double.infinity,
      child: engagement
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.tertiary,
                foregroundColor: scheme.onTertiary,
              ),
              onPressed: onPressed,
              child: label,
            )
          : OutlinedButton(onPressed: onPressed, child: label),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, required this.action});

  final Task task;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  WeekStatusChip(indication: task.statusIndication),
                  Text(
                    _dayLabel(task.dueAt!),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              task.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                height: 28 / 22,
              ),
            ),
            const SizedBox(height: 12),
            action,
          ],
        ),
      ),
    );
  }
}

/// Une ligne de « Pris en charge » : le jour en gras, la tâche, puis qui s'en occupe.
class _TakenRow extends StatelessWidget {
  const _TakenRow({required this.task, required this.assignee});

  final Task task;
  final String assignee;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strong = const TextStyle(fontWeight: FontWeight.w700);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(Icons.check_circle, size: 28, color: theme.extension<SimoneCouleurs>()!.statutOk),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: _weekdays[task.dueAt!.toLocal().weekday - 1], style: strong),
                  TextSpan(text: ', ${task.title}, '),
                  TextSpan(
                    text: assignee,
                    style: strong.copyWith(color: theme.colorScheme.primary),
                  ),
                ],
              ),
              style: theme.textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }
}

const _days = ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.'];
const _weekdays = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];

/// Échéance courte, à l'heure locale, par exemple « Jeu. 10, 10 h » ou
/// « Sam. 12, 9 h 30 » : la semaine se lit sans mois ni année.
String _dayLabel(DateTime dueAt) {
  final local = dueAt.toLocal();
  final minutes = local.minute == 0 ? '' : ' ${local.minute.toString().padLeft(2, '0')}';
  return '${_days[local.weekday - 1]} ${local.day}, ${local.hour} h$minutes';
}
