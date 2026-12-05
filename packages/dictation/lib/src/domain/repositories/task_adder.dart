import 'package:vca_shared/vca_shared.dart';

import '../entities/proposals.dart';

/// Ajoute une tâche au planning d'une personne aidée. La composition le branche
/// sur `CreateTask` de la feature tasks : le domain de la dictée n'en dépend pas.
abstract interface class TaskAdder {
  Future<Result<void>> addTask({
    required String careRecipientId,
    required String title,
    required ProposedTaskType type,
    DateTime? dueAt,
    String note,
    double? amount,
  });
}
