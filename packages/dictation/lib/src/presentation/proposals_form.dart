import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/proposals.dart';
import '../domain/usecases/add_proposals.dart';

/// Les propositions d'une dictée, modifiables une à une, puis « Enregistrer »
/// pour les ajouter au planning. Rien n'est enregistré sans cet appui.
class ProposalsForm extends StatefulWidget {
  const ProposalsForm({
    super.key,
    required this.careRecipientId,
    required this.proposals,
    required this.addProposals,
  });

  final String careRecipientId;
  final Proposals proposals;
  final AddProposals addProposals;

  @override
  State<ProposalsForm> createState() => _ProposalsFormState();
}

class _TaskDraft {
  _TaskDraft(ProposedTask task)
    : title = TextEditingController(text: task.title),
      note = TextEditingController(text: task.note),
      amount = TextEditingController(
        text: task.amount == null ? '' : amountText(task.amount!),
      ),
      type = task.type,
      dueAt = task.dueAt?.toLocal();

  final TextEditingController title;
  final TextEditingController note;

  /// Montant, montré seulement quand la tâche est de type `depense`.
  final TextEditingController amount;
  ProposedTaskType type;
  DateTime? dueAt;
}

class _ExpenseDraft {
  _ExpenseDraft(ProposedExpense expense)
    : title = TextEditingController(text: expense.title),
      amount = TextEditingController(
        text: expense.amount == null ? '' : amountText(expense.amount!),
      ),
      date = expense.date?.toLocal();

  final TextEditingController title;
  final TextEditingController amount;
  DateTime? date;
}

class _ProposalsFormState extends State<ProposalsForm> {
  late final List<_TaskDraft> _tasks = [
    for (final t in widget.proposals.tasks) _TaskDraft(t),
  ];
  late final List<_ExpenseDraft> _expenses = [
    for (final e in widget.proposals.expenses) _ExpenseDraft(e),
  ];

  /// Tous les brouillons créés, retirés compris : leurs champs se libèrent à la
  /// fermeture de l'écran, pas pendant que la liste se redessine.
  late final List<TextEditingController> _controllers = [
    for (final t in _tasks) ...[t.title, t.note, t.amount],
    for (final e in _expenses) ...[e.title, e.amount],
  ];

  bool _sending = false;
  String? _error;
  String? _success;

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isEmpty => _tasks.isEmpty && _expenses.isEmpty;

  /// La date puis l'heure : annuler l'une ou l'autre garde l'échéance d'avant.
  Future<void> _pickDueAt(_TaskDraft draft) async {
    final initial = draft.dueAt ?? DateTime.now();
    final date = await _pickDate(initial);
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(
      () => draft.dueAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _pickExpenseDate(_ExpenseDraft draft) async {
    final date = await _pickDate(draft.date ?? DateTime.now());
    if (date == null || !mounted) return;
    setState(() => draft.date = date);
  }

  Future<DateTime?> _pickDate(DateTime initial) => showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );

  Future<void> _save() async {
    if (_sending || _isEmpty) return;
    // Les mêmes objets reviennent dans `remaining` : ils disent quels brouillons garder.
    final taskOf = Map<ProposedTask, _TaskDraft>.identity();
    final expenseOf = Map<ProposedExpense, _ExpenseDraft>.identity();
    for (final draft in _tasks) {
      double? amount;
      if (draft.type == ProposedTaskType.depense) {
        switch (parseProposedAmount(draft.amount.text)) {
          case Err(:final error):
            return _showError(error);
          case Ok(:final value):
            amount = value;
        }
      }
      taskOf[ProposedTask(
            title: draft.title.text,
            type: draft.type,
            dueAt: draft.dueAt,
            note: draft.note.text,
            amount: amount,
          )] =
          draft;
    }
    for (final draft in _expenses) {
      switch (parseProposedAmount(draft.amount.text)) {
        case Err(:final error):
          return _showError(error);
        case Ok(:final value):
          expenseOf[ProposedExpense(
                title: draft.title.text,
                amount: value,
                date: draft.date,
              )] =
              draft;
      }
    }
    setState(() {
      _sending = true;
      _error = null;
      _success = null;
    });
    final result = await widget.addProposals(
      careRecipientId: widget.careRecipientId,
      proposals: Proposals(
        tasks: taskOf.keys.toList(),
        expenses: expenseOf.keys.toList(),
      ),
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      switch (result) {
        case Err(:final error):
          _error = error.message;
        case Ok(value: final outcome):
          final remaining = outcome.remaining;
          _tasks
            ..clear()
            ..addAll(remaining.tasks.map((t) => taskOf[t]!));
          _expenses
            ..clear()
            ..addAll(remaining.expenses.map((e) => expenseOf[e]!));
          if (_isEmpty) {
            _success = addedLabel(outcome.addedCount);
          } else {
            final titles = [
              for (final t in remaining.tasks) t.title.trim(),
              for (final e in remaining.expenses) e.title.trim(),
            ];
            _error =
                '${partialLabel(outcome.addedCount)} Restent à enregistrer : '
                        '${titles.join(', ')}. ${outcome.error?.message ?? ''}'
                    .trim();
          }
      }
    });
  }

  /// Le message d'échec nomme les propositions d'avant le retrait : il ne dit
  /// plus vrai, on l'efface.
  void _remove(void Function() removal) => setState(() {
    removal();
    _error = null;
  });

  void _showError(AppError error) => setState(() {
    _error = error.message;
    _success = null;
  });

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    final error = _error;
    final success = _success;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_tasks.isNotEmpty) Text('Tâches proposées', style: title),
        for (final draft in _tasks) _taskCard(draft),
        if (_expenses.isNotEmpty) Text('Dépenses proposées', style: title),
        for (final draft in _expenses) _expenseCard(draft),
        if (_isEmpty && success == null)
          const Text('Tu as retiré toutes les propositions.'),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        if (success != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(success),
            ),
          ),
        if (!_isEmpty)
          Center(
            child: FilledButton.icon(
              onPressed: _sending ? null : _save,
              icon: const Icon(Icons.check),
              label: const Text('Enregistrer'),
            ),
          ),
      ],
    );
  }

  Widget _taskCard(_TaskDraft draft) => Card(
    key: ObjectKey(draft),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: draft.title,
                  decoration: const InputDecoration(labelText: 'Titre'),
                ),
              ),
              IconButton(
                tooltip: 'Retirer cette tâche',
                icon: const Icon(Icons.delete_outline),
                onPressed: _sending
                    ? null
                    : () => _remove(() => _tasks.remove(draft)),
              ),
            ],
          ),
          DropdownButtonFormField<ProposedTaskType>(
            initialValue: draft.type,
            decoration: const InputDecoration(labelText: 'Type'),
            items: [
              for (final type in ProposedTaskType.values)
                DropdownMenuItem(
                  value: type,
                  child: Text(proposedTaskTypeLabel(type)),
                ),
            ],
            onChanged: (type) =>
                setState(() => draft.type = type ?? draft.type),
          ),
          if (draft.type == ProposedTaskType.depense)
            TextField(
              controller: draft.amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Montant en euros'),
            ),
          _dateRow(
            label: dueAtLabel(draft.dueAt),
            changeLabel: "Changer l'échéance",
            clearLabel: 'Sans échéance',
            onChange: () => _pickDueAt(draft),
            onClear: draft.dueAt == null
                ? null
                : () => setState(() => draft.dueAt = null),
          ),
          TextField(
            controller: draft.note,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
        ],
      ),
    ),
  );

  Widget _expenseCard(_ExpenseDraft draft) => Card(
    key: ObjectKey(draft),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: draft.title,
                  decoration: const InputDecoration(labelText: 'Titre'),
                ),
              ),
              IconButton(
                tooltip: 'Retirer cette dépense',
                icon: const Icon(Icons.delete_outline),
                onPressed: _sending
                    ? null
                    : () => _remove(() => _expenses.remove(draft)),
              ),
            ],
          ),
          TextField(
            controller: draft.amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Montant en euros'),
          ),
          _dateRow(
            label: expenseDateLabel(draft.date),
            changeLabel: 'Changer la date',
            clearLabel: 'Sans date',
            onChange: () => _pickExpenseDate(draft),
            onClear: draft.date == null
                ? null
                : () => setState(() => draft.date = null),
          ),
        ],
      ),
    ),
  );

  Widget _dateRow({
    required String label,
    required String changeLabel,
    required String clearLabel,
    required VoidCallback onChange,
    required VoidCallback? onClear,
  }) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(label),
        TextButton(onPressed: onChange, child: Text(changeLabel)),
        if (onClear != null)
          TextButton(onPressed: onClear, child: Text(clearLabel)),
      ],
    ),
  );
}

String proposedTaskTypeLabel(ProposedTaskType type) => switch (type) {
  ProposedTaskType.rdv => 'Rendez-vous',
  ProposedTaskType.course => 'Course',
  ProposedTaskType.depense => 'Dépense',
  ProposedTaskType.accompagnement => 'Accompagnement',
};

/// Par exemple « Le 9/12/2026 à 14h30 ».
String dueAtLabel(DateTime? dueAt) {
  if (dueAt == null) return 'Sans échéance';
  final minutes = dueAt.minute.toString().padLeft(2, '0');
  return 'Le ${dueAt.day}/${dueAt.month}/${dueAt.year} à ${dueAt.hour}h$minutes';
}

/// Par exemple « Le 8/12/2026 ».
String expenseDateLabel(DateTime? date) =>
    date == null ? 'Sans date' : 'Le ${date.day}/${date.month}/${date.year}';

/// Montant à modifier, à la française et sans zéros inutiles : « 23,5 », « 12 ».
String amountText(double amount) {
  final text = amount == amount.roundToDouble()
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return text.replaceAll('.', ',');
}

String addedLabel(int count) => count == 1
    ? '1 proposition enregistrée dans le planning.'
    : '$count propositions enregistrées dans le planning.';

String partialLabel(int count) => switch (count) {
  0 => 'Aucune proposition enregistrée.',
  1 => '1 proposition enregistrée.',
  _ => '$count propositions enregistrées.',
};
