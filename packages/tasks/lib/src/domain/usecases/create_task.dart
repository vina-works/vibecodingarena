import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';
import '../repositories/task_repository.dart';
import 'list_tasks.dart';

/// Longueur maximale d'un titre, la même que la contrainte de `tasks.title`.
const maxTitleLength = 200;

const emptyTitleError = AppError(AppErrorCode.validation, 'Donne un titre à la tâche.');
const titleTooLongError = AppError(
  AppErrorCode.validation,
  'Le titre ne doit pas dépasser $maxTitleLength caractères.',
);
const missingTypeError = AppError(AppErrorCode.validation, 'Choisis le type de la tâche.');
const invalidAmountError =
    AppError(AppErrorCode.validation, 'Écris le montant en chiffres, par exemple 12,50.');
const notSignedInToCreateError =
    AppError(AppErrorCode.unauthenticated, 'Reconnecte-toi pour ajouter une tâche.');

typedef CreateTask = Future<Result<Task>> Function({required String careRecipientId,
    required String title, required TaskType? type, DateTime? dueAt, String note, double? amount});

/// « Ajouter une tâche » au planning d'une personne aidée. La tâche naît en
/// `a_faire`, sans responsable : la base pose le statut par défaut.
///
/// Le montant ne compte que pour une dépense : pour un autre type, il est ignoré.
/// [currentUserId] vient de la composition : le domain ne connaît pas la session.
CreateTask makeCreateTask({
  required TaskRepository repository,
  required String? Function() currentUserId,
}) =>
    ({required String careRecipientId, required String title, required TaskType? type,
        DateTime? dueAt, String note = '', double? amount}) async {
      if (careRecipientId.trim().isEmpty) return const Result.err(noCareRecipientError);
      final trimmedTitle = title.trim();
      if (trimmedTitle.isEmpty) return const Result.err(emptyTitleError);
      if (trimmedTitle.length > maxTitleLength) return const Result.err(titleTooLongError);
      if (type == null) return const Result.err(missingTypeError);
      final keptAmount = type == TaskType.depense ? amount : null;
      if (keptAmount != null && (!keptAmount.isFinite || keptAmount <= 0)) {
        return const Result.err(invalidAmountError);
      }
      final userId = currentUserId();
      if (userId == null || userId.isEmpty) return const Result.err(notSignedInToCreateError);
      return repository.createTask(careRecipientId: careRecipientId, title: trimmedTitle,
          type: type, dueAt: dueAt, note: note.trim(), amount: keptAmount, createdBy: userId);
    };

/// Lit un montant saisi à la française (« 12,50 », « 1 234,5 »). Un champ vide
/// donne `null` : le montant reste à préciser.
Result<double?> parseAmount(String text) {
  final cleaned = text.replaceAll(RegExp(r'[\s  €]'), '').replaceAll(',', '.');
  if (cleaned.isEmpty) return const Result.ok(null);
  final amount = RegExp(r'^\d+(\.\d+)?$').hasMatch(cleaned) ? double.tryParse(cleaned) : null;
  if (amount == null || !amount.isFinite || amount <= 0) {
    return const Result.err(invalidAmountError);
  }
  return Result.ok(amount);
}
