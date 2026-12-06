import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/equity_counter.dart';
import '../domain/entities/task.dart';
import '../domain/usecases/can_see_equity_counter.dart';
import '../domain/usecases/complete_task.dart';
import '../domain/usecases/create_task.dart';
import '../domain/usecases/get_equity_counter.dart';
import '../domain/usecases/list_payers.dart';
import '../domain/usecases/list_tasks.dart';
import '../domain/usecases/list_tasks_of_type.dart';
import '../domain/usecases/take_task.dart';
import 'create_task_page.dart';
import 'month_calendar.dart';
import 'task_detail_page.dart';
import 'task_labels.dart';
import 'task_status_badge.dart';

/// Les vues de l'écran : tout le planning, seulement les dépenses, ou le
/// compteur d'équité (réservé à l'aidant principal).
enum _View { planning, expenses, equity }

/// Écran Planning : les tâches de la personne aidée, la plus proche échéance en haut.
/// La vue Dépenses ne montre que les tâches de type `depense`, avec montant et statut.
/// La vue Équité montre le compteur d'équité, seulement à l'aidant principal.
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
    this.getEquityCounter,
    this.canSeeEquityCounter,
    this.now = DateTime.now,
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

  /// Compteur d'équité. Sans lui, ou quand il ne rend rien pour le profil
  /// connecté, l'écran n'affiche pas la vue Équité.
  final GetEquityCounter? getEquityCounter;

  /// Décide d'afficher la vue Équité, sans calculer le compteur. Sans lui,
  /// l'écran n'affiche pas la vue Équité.
  final CanSeeEquityCounter? canSeeEquityCounter;

  /// L'heure qui fixe aujourd'hui dans le calendrier. Les tests la figent.
  final DateTime Function() now;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  _View _view = _View.planning;

  /// Le mois affiché (son premier jour) et le jour choisi, dont la liste suit.
  late DateTime _month;
  late DateTime _selectedDay;

  /// Null pendant le chargement.
  Result<List<Task>>? _result;

  /// Numéro du dernier chargement lancé. Une réponse plus ancienne arrive
  /// parfois après : on l'ignore pour ne pas montrer le planning d'un autre proche.
  int _request = 0;

  /// Le compteur de la vue Équité. Null pendant le chargement.
  Result<EquityCounter?>? _counter;

  /// Vrai quand le profil connecté est l'aidant principal du proche choisi.
  /// Faux tant qu'on ne le sait pas, et quand la vérification échoue : le
  /// planning reste alors tel quel, sans message.
  bool _canSeeEquity = false;
  int _equityCheck = 0;

  /// Vrai quand la dernière vérification du rôle a échoué : « Réessayer » la
  /// relance, pour qu'une coupure passagère ne cache pas « Équité » jusqu'au
  /// prochain changement de proche.
  bool _equityCheckFailed = false;

  @override
  void initState() {
    super.initState();
    _selectedDay = DateUtils.dateOnly(widget.now());
    _month = DateTime(_selectedDay.year, _selectedDay.month);
    _fetch();
    _checkEquity();
  }

  @override
  void didUpdateWidget(TasksPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // L'onglet reste monté (IndexedStack) : changer de proche doit recharger.
    if (oldWidget.careRecipientId != widget.careRecipientId) {
      _result = null;
      _counter = null;
      // Le compteur d'un proche ne s'affiche jamais pour un autre : on repart
      // du planning le temps de vérifier le rôle sur le nouveau.
      _canSeeEquity = false;
      _equityCheckFailed = false;
      if (_view == _View.equity) _view = _View.planning;
      _fetch();
      _checkEquity();
    }
  }

  void _retry() {
    setState(() {
      _result = null;
      _counter = null;
    });
    _fetch();
    if (_equityCheckFailed) _checkEquity();
  }

  void _select(_View view) {
    if (view == _view) return;
    setState(() {
      _view = view;
      _result = null;
      _counter = null;
    });
    _fetch();
  }

  Future<void> _checkEquity() async {
    final check = ++_equityCheck;
    final id = widget.careRecipientId;
    final canSeeEquityCounter = widget.canSeeEquityCounter;
    // Sans GetEquityCounter, la vue Équité n'aurait rien à montrer.
    if (id == null || canSeeEquityCounter == null || widget.getEquityCounter == null) return;
    final result = await canSeeEquityCounter(id);
    if (!mounted || check != _equityCheck) return;
    setState(() {
      _equityCheckFailed = result is Err;
      _canSeeEquity = result.when(ok: (canSee) => canSee, err: (_) => false);
    });
  }

  Future<void> _fetch() async {
    final request = ++_request;
    final id = widget.careRecipientId;
    if (_view == _View.equity) {
      final counter = id == null
          ? const Result<EquityCounter?>.err(noCareRecipientError)
          : await widget.getEquityCounter!(id);
      if (!mounted || request != _request) return;
      setState(() => _counter = counter);
      return;
    }
    final result = id == null
        ? const Result<List<Task>>.err(noCareRecipientError)
        : await switch (_view) {
            _View.planning => widget.listTasks(careRecipientId: id),
            _View.expenses => widget.listTasksOfType(careRecipientId: id, type: TaskType.depense),
            _View.equity => throw StateError('La vue Équité ne charge pas de tâches.'),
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
            segments: [
              const ButtonSegment(value: _View.planning, label: Text('Planning')),
              const ButtonSegment(value: _View.expenses, label: Text('Dépenses')),
              if (_canSeeEquity) const ButtonSegment(value: _View.equity, label: Text('Équité')),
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
    if (_view == _View.equity) return _equityContent();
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
          : !expenses
          ? _planning(tasks)
          : ListView.separated(
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => _expenseTile(tasks[i]),
            ),
      err: (error) => _Message(
        text: error.message,
        liveRegion: true,
        action: TextButton(onPressed: _retry, child: const Text('Réessayer')),
      ),
    );
  }

  /// Le mois en haut, puis les tâches du jour choisi. Les tâches sans échéance
  /// n'ont pas de jour : elles restent visibles à part, sous le jour.
  Widget _planning(List<Task> tasks) {
    final byDay = <DateTime, List<Task>>{};
    final undated = <Task>[];
    for (final task in tasks) {
      final dueAt = task.dueAt;
      if (dueAt == null) {
        undated.add(task);
      } else {
        byDay.putIfAbsent(DateUtils.dateOnly(dueAt.toLocal()), () => []).add(task);
      }
    }
    final dayTasks = byDay[_selectedDay] ?? const <Task>[];
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        MonthCalendar(
          month: _month,
          selectedDay: _selectedDay,
          today: DateUtils.dateOnly(widget.now()),
          marks: {
            for (final entry in byDay.entries)
              entry.key: ?dayMarkOf(entry.value),
          },
          onSelectDay: (day) => setState(() => _selectedDay = day),
          onChangeMonth: _showMonth,
        ),
        const SizedBox(height: 12),
        const CalendarLegend(),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Semantics(
                    header: true,
                    child: Text(_dayTitle(_selectedDay), style: textTheme.titleLarge),
                  ),
                ),
                if (dayTasks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text("Rien n'est prévu ce jour."),
                  )
                else
                  ..._separated(dayTasks),
              ],
            ),
          ),
        ),
        if (undated.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
            child: Semantics(
              header: true,
              child: Text('Sans échéance', style: textTheme.titleMedium),
            ),
          ),
          ..._separated(undated),
        ],
      ],
    );
  }

  Iterable<Widget> _separated(List<Task> tasks) sync* {
    for (var i = 0; i < tasks.length; i++) {
      if (i > 0) yield const Divider(height: 1);
      yield _taskTile(tasks[i]);
    }
  }

  /// Le mois en cours rouvre sur aujourd'hui, un autre mois sur son premier jour.
  void _showMonth(DateTime month) {
    final today = DateUtils.dateOnly(widget.now());
    setState(() {
      _month = month;
      _selectedDay = DateUtils.isSameMonth(month, today) ? today : month;
    });
  }

  Widget _equityContent() {
    final counter = _counter;
    if (counter == null) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: "Chargement du compteur d'équité"),
      );
    }
    return counter.when(
      ok: (counter) => counter == null
          ? const _Message(text: "Le compteur d'équité est réservé à l'aidant principal du cercle.")
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Semantics(
                    header: true,
                    child: Text("Compteur d'équité",
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text('Les tâches faites par leur responsable et les dépenses payées, '
                      'pour chaque membre du cercle.'),
                ),
                for (final share in counter.shares) _shareTile(share),
              ],
            ),
      err: (error) => _Message(
        text: error.message,
        liveRegion: true,
        action: TextButton(onPressed: _retry, child: const Text('Réessayer')),
      ),
    );
  }

  Widget _shareTile(EquityShare share) => ListTile(
        title: Text(equityShareLabel(share, currentUserId: widget.currentUserId?.call())),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tâches faites : ${share.doneTasks}'),
            Text('Dépenses payées : ${amountLabel(share.paidAmount)}'),
          ],
        ),
      );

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
          onTakeConflict: _fetch,
        ),
      ),
    );
  }

  /// Au retour du formulaire, le planning se recharge et s'ouvre sur le jour
  /// de la nouvelle tâche, pour qu'on la voie à sa place.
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
    if (created.dueAt case final dueAt?) {
      _selectedDay = DateUtils.dateOnly(dueAt.toLocal());
      _month = DateTime(_selectedDay.year, _selectedDay.month);
    }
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

const _dayNames = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];

/// Par exemple « Jeudi 10 décembre ».
String _dayTitle(DateTime day) =>
    '${_dayNames[day.weekday - 1]} ${day.day} ${monthNames[day.month - 1]}';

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
