import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/payer.dart';
import '../domain/entities/task.dart';
import '../domain/usecases/complete_task.dart';
import '../domain/usecases/list_payers.dart';
import '../domain/usecases/take_task.dart';
import 'task_labels.dart';

/// Détail d'une tâche du planning, avec « Je m'en occupe » et « Fait ».
///
/// Il s'affiche à partir de la tâche déjà chargée par le planning : pas de
/// requête de plus à l'ouverture. Sans use cases, il reste en lecture seule.
class TaskDetailPage extends StatefulWidget {
  const TaskDetailPage({
    super.key,
    required this.task,
    required this.currentUserId,
    this.takeTask,
    this.completeTask,
    this.listPayers,
    this.onTaskChanged,
    this.onTakeConflict,
  });

  final Task task;

  /// Profil connecté, pour écrire « Toi » quand c'est lui le responsable.
  final String? currentUserId;

  final TakeTask? takeTask;
  final CompleteTask? completeTask;

  /// Payeurs à proposer quand une dépense est marquée faite. Sans lui, le
  /// profil connecté est le payeur, sans choix.
  final ListPayers? listPayers;

  /// Reçoit la tâche enregistrée après chaque action réussie, pour le planning.
  final ValueChanged<Task>? onTaskChanged;

  /// Appelé quand la prise en charge est refusée parce qu'un autre membre a
  /// pris la tâche : le planning se recharge pour montrer l'état de la base.
  final VoidCallback? onTakeConflict;

  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  late Task _task = widget.task;
  final _note = TextEditingController();
  bool _sending = false;

  /// Vrai après un refus de prise en charge : la tâche affichée est périmée.
  bool _takenByOther = false;
  String? _error;

  bool get _canTake =>
      widget.takeTask != null &&
      !_takenByOther &&
      _task.assignedTo == null && _task.status != TaskStatus.fait;

  bool get _canComplete => widget.completeTask != null && _task.status != TaskStatus.fait;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _take() async {
    final conflict = await _run(widget.takeTask!(_task), "C'est noté, tu t'en occupes.");
    if (!conflict || !mounted) return;
    setState(() => _takenByOther = true);
    widget.onTakeConflict?.call();
  }

  /// La note, et le payeur d'une dépense, se demandent dans une fenêtre :
  /// « Annuler » ne touche pas à la tâche.
  Future<void> _complete() async {
    final isExpense = _task.type == TaskType.depense;
    final completion = await showDialog<_Completion>(
      context: context,
      builder: (context) => _CompleteDialog(
        note: _note,
        careRecipientId: _task.careRecipientId,
        currentUserId: widget.currentUserId,
        listPayers: isExpense ? widget.listPayers : null,
      ),
    );
    if (completion == null || !mounted) return;
    await _run(
      widget.completeTask!(_task, note: _note.text, paidBy: completion.paidBy),
      'Tâche marquée faite.',
    );
  }

  /// Rend vrai quand la base a refusé l'action pour cause de conflit.
  Future<bool> _run(Future<Result<Task>> action, String success) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final res = await action;
    if (!mounted) return false;
    setState(() => _sending = false);
    res.when(
      ok: (updated) {
        setState(() => _task = updated);
        widget.onTaskChanged?.call(updated);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
      },
      err: (error) => setState(() => _error = error.message),
    );
    return res is Err<Task> && res.error.code == AppErrorCode.conflict;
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
          if (task.type == TaskType.depense) ...[
            _Field(label: 'Montant', value: amountLabel(task.amount)),
            _Field(
              label: 'Payeur',
              value: payerLabel(task, currentUserId: widget.currentUserId),
            ),
          ],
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

/// Ce que la fenêtre « Marquer la tâche faite » rend quand on enregistre.
class _Completion {
  const _Completion(this.paidBy);

  /// Payeur choisi. Null quand il n'y a pas de choix : le use case pose alors
  /// le profil connecté pour une dépense.
  final String? paidBy;
}

/// La fenêtre de « Fait » : la note, et pour une dépense le choix du payeur
/// parmi les membres du cercle, soi-même par défaut quand on en fait partie.
class _CompleteDialog extends StatefulWidget {
  const _CompleteDialog({
    required this.note,
    required this.careRecipientId,
    required this.currentUserId,
    required this.listPayers,
  });

  final TextEditingController note;
  final String careRecipientId;
  final String? currentUserId;

  /// Null hors dépense : la fenêtre ne demande alors que la note.
  final ListPayers? listPayers;

  @override
  State<_CompleteDialog> createState() => _CompleteDialogState();
}

class _CompleteDialogState extends State<_CompleteDialog> {
  /// Null pendant le chargement des payeurs.
  List<Payer>? _payers;
  String? _paidBy;
  String? _payerMessage;

  /// Vrai quand le profil connecté n'est pas un payeur valable (invitation pas
  /// encore acceptée) : il doit choisir un membre avant d'enregistrer, sinon le
  /// use case le poserait comme payeur et la base refuserait.
  bool _mustChoose = false;

  bool get _asksPayer => widget.listPayers != null;

  @override
  void initState() {
    super.initState();
    if (_asksPayer) _loadPayers();
  }

  Future<void> _loadPayers() async {
    final res = await widget.listPayers!(widget.careRecipientId);
    if (!mounted) return;
    final me = widget.currentUserId;
    setState(() {
      switch (res) {
        case Ok(value: final payers):
          // Seuls les payeurs que la base accepte sont proposés : soi-même par
          // défaut si on en fait partie, sinon un choix à faire.
          _payers = payers;
          final isPayer = payers.any((p) => p.profileId == me);
          _paidBy = isPayer ? me : null;
          _mustChoose = !isPayer;
          if (!isPayer) _payerMessage = payers.isEmpty ? _noPayerMessage : _notMemberMessage;
        case Err(:final error):
          // Liste inconnue : on garde le profil connecté, comme sans choix.
          _payerMessage = '${error.message} Tu restes le payeur.';
          _payers = [if (me != null) Payer(profileId: me)];
          _paidBy = me;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final payers = _payers;
    final loading = _asksPayer && payers == null;
    final payerMessage = _payerMessage;
    return AlertDialog(
      title: const Text('Marquer la tâche faite'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_asksPayer) ...[
              if (loading)
                Center(
                  child: Semantics(
                    label: 'Chargement des membres du cercle',
                    child: const CircularProgressIndicator(),
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _paidBy,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Qui a payé ?'),
                  items: [
                    for (final payer in payers!)
                      DropdownMenuItem(
                        value: payer.profileId,
                        child: Text(payerChoiceLabel(payer, currentUserId: widget.currentUserId)),
                      ),
                  ],
                  onChanged: (value) => setState(() => _paidBy = value),
                ),
              if (payerMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(payerMessage,
                        style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: widget.note,
              autofocus: !_asksPayer,
              maxLines: 4,
              minLines: 1,
              decoration: const InputDecoration(labelText: 'Note (facultative)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          onPressed: loading || (_mustChoose && _paidBy == null)
              ? null
              : () => Navigator.pop(context, _Completion(_paidBy)),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

const _notMemberMessage = "Tu n'as pas encore rejoint ce cercle : choisis le membre qui a payé.";
const _noPayerMessage =
    "Tu n'as pas encore rejoint ce cercle, et aucun membre ne peut être désigné comme payeur.";

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(title: Text(label), subtitle: Text(value));
}
