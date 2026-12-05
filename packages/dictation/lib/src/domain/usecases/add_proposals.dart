import 'package:vca_shared/vca_shared.dart';

import '../entities/proposals.dart';
import '../repositories/task_adder.dart';

/// Longueur maximale d'un titre, la même que la contrainte de `tasks.title`.
const maxProposalTitleLength = 200;

const noCareRecipientToAddError =
    AppError(AppErrorCode.validation, "Choisis la personne aidée avant d'enregistrer.");
const nothingToAddError =
    AppError(AppErrorCode.validation, "Il n'y a plus rien à enregistrer.");
const emptyProposalTitleError =
    AppError(AppErrorCode.validation, 'Donne un titre à chaque tâche et à chaque dépense.');
const proposalTitleTooLongError = AppError(AppErrorCode.validation,
    'Un titre ne doit pas dépasser $maxProposalTitleLength caractères.');
const missingExpenseAmountError = AppError(AppErrorCode.validation,
    'Écris le montant de chaque dépense, plus grand que zéro, par exemple 12,50.');
const invalidExpenseAmountError =
    AppError(AppErrorCode.validation, 'Écris le montant en chiffres, par exemple 12,50.');

/// Ce qu'a donné l'ajout des propositions au planning.
class ProposalsAdding {
  const ProposalsAdding({required this.addedCount, required this.remaining, this.error});

  /// Nombre de tâches créées.
  final int addedCount;

  /// Les propositions qui n'ont pas pu être ajoutées, les mêmes objets que ceux
  /// reçus. Vide quand tout est enregistré.
  final Proposals remaining;

  /// La première erreur rencontrée. Null quand tout est enregistré.
  final AppError? error;
}

typedef AddProposals = Future<Result<ProposalsAdding>> Function(
    {required String careRecipientId, required Proposals proposals});

/// « Enregistrer les propositions » : crée une tâche par proposition retenue,
/// une dépense devenant une tâche de type `depense` avec son montant.
///
/// Tout est vérifié avant la première écriture : une proposition invalide
/// n'enregistre rien. Une écriture qui échoue n'arrête pas les autres ; le
/// résultat dit lesquelles restent à enregistrer.
AddProposals makeAddProposals({required TaskAdder adder}) =>
    ({required String careRecipientId, required Proposals proposals}) async {
      if (careRecipientId.trim().isEmpty) return const Result.err(noCareRecipientToAddError);
      if (proposals.tasks.isEmpty && proposals.expenses.isEmpty) {
        return const Result.err(nothingToAddError);
      }
      final titles = [
        for (final task in proposals.tasks) task.title,
        for (final expense in proposals.expenses) expense.title,
      ];
      for (final title in titles) {
        final trimmed = title.trim();
        if (trimmed.isEmpty) return const Result.err(emptyProposalTitleError);
        if (trimmed.length > maxProposalTitleLength) {
          return const Result.err(proposalTitleTooLongError);
        }
      }
      // Une tâche passée en type `depense` est une dépense : même exigence de montant.
      final amounts = [
        for (final task in proposals.tasks)
          if (task.type == ProposedTaskType.depense) task.amount,
        for (final expense in proposals.expenses) expense.amount,
      ];
      for (final amount in amounts) {
        if (amount == null || !amount.isFinite || amount <= 0) {
          return const Result.err(missingExpenseAmountError);
        }
      }

      var added = 0;
      AppError? firstError;
      final remainingTasks = <ProposedTask>[];
      final remainingExpenses = <ProposedExpense>[];
      for (final task in proposals.tasks) {
        final result = await adder.addTask(careRecipientId: careRecipientId,
            title: task.title.trim(), type: task.type, dueAt: task.dueAt, note: task.note.trim(),
            amount: task.type == ProposedTaskType.depense ? task.amount : null);
        switch (result) {
          case Ok():
            added++;
          case Err(:final error):
            firstError ??= error;
            remainingTasks.add(task);
        }
      }
      for (final expense in proposals.expenses) {
        final result = await adder.addTask(careRecipientId: careRecipientId,
            title: expense.title.trim(), type: ProposedTaskType.depense, dueAt: expense.date,
            amount: expense.amount);
        switch (result) {
          case Ok():
            added++;
          case Err(:final error):
            firstError ??= error;
            remainingExpenses.add(expense);
        }
      }
      return Result.ok(ProposalsAdding(
        addedCount: added,
        remaining: Proposals(tasks: remainingTasks, expenses: remainingExpenses),
        error: firstError,
      ));
    };

/// Lit un montant saisi à la française (« 12,50 », « 1 234,5 », « 8 € »). Un
/// champ vide donne `null` : l'ajout le refusera avec son propre message.
Result<double?> parseProposedAmount(String text) {
  final cleaned = text.replaceAll(RegExp(r'[\s  €]'), '').replaceAll(',', '.');
  if (cleaned.isEmpty) return const Result.ok(null);
  final amount = RegExp(r'^-?\d+(\.\d+)?$').hasMatch(cleaned) ? double.tryParse(cleaned) : null;
  if (amount == null || !amount.isFinite) return const Result.err(invalidExpenseAmountError);
  return Result.ok(amount);
}
