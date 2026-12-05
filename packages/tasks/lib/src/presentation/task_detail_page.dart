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
/// parmi les membres du cercle, soi-même par défaut.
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
  String? _loadError;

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
      final payers = res.when(
        ok: (payers) => payers,
        err: (error) {
          _loadError = '${error.message} Tu restes le payeur.';
          return const <Payer>[];
        },
      );
      // Soi-même reste toujours proposé : c'est le choix par défaut.
      _payers = [
        if (me != null && payers.every((p) => p.profileId != me)) Payer(profileId: me),
        ...payers,
      ];
      _paidBy = me ?? (_payers!.isEmpty ? null : _payers!.first.profileId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final payers = _payers;
    final loading = _asksPayer && payers == null;
    final loadError = _loadError;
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
              if (loadError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(loadError,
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
          onPressed: loading ? null : () => Navigator.pop(context, _Completion(_paidBy)),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(title: Text(label), subtitle: Text(value));
}
