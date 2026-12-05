import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';
import '../repositories/task_repository.dart';

/// Erreur quand aucune personne aidée n'est choisie.
const noCareRecipientError = AppError(
  AppErrorCode.validation,
  "Choisis d'abord un proche dans l'onglet Cercle.",
);

typedef ListTasks = Future<Result<List<Task>>> Function({required String careRecipientId});

/// Le planning d'une personne aidée : la plus proche échéance en premier,
/// les tâches sans échéance à la fin.
///
/// Le tri est refait ici pour que l'ordre du planning ne dépende pas de la data.
ListTasks makeListTasks({required TaskRepository repository}) =>
    ({required String careRecipientId}) async {
      if (careRecipientId.trim().isEmpty) {
        return const Result.err(noCareRecipientError);
      }
      final res = await repository.listTasks(careRecipientId: careRecipientId);
      return res.when(
        ok: (tasks) => Result.ok(sortByDueAt(tasks)),
        err: Result.err,
      );
    };

/// Tri stable par échéance croissante, les tâches sans échéance à la fin.
List<Task> sortByDueAt(List<Task> tasks) {
  final indexed = [for (var i = 0; i < tasks.length; i++) (i, tasks[i])];
  indexed.sort((a, b) {
    final da = a.$2.dueAt;
    final db = b.$2.dueAt;
    final byDue = switch ((da, db)) {
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
      (final x?, final y?) => x.compareTo(y),
    };
    return byDue != 0 ? byDue : a.$1.compareTo(b.$1);
  });
  return [for (final (_, task) in indexed) task];
}
