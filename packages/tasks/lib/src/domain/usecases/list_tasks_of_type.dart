import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';
import '../repositories/task_repository.dart';
import 'list_tasks.dart';

typedef ListTasksOfType = Future<Result<List<Task>>> Function({
  required String careRecipientId,
  required TaskType type,
});

/// Les tâches d'un seul type (par exemple les dépenses), dans l'ordre du planning.
///
/// Le filtre se fait ici, sur la liste du planning, pour que le contrat du
/// repository ne change pas.
ListTasksOfType makeListTasksOfType({required TaskRepository repository}) {
  final listTasks = makeListTasks(repository: repository);
  return ({required String careRecipientId, required TaskType type}) async {
    final res = await listTasks(careRecipientId: careRecipientId);
    return res.when(
      ok: (tasks) => Result.ok([for (final task in tasks) if (task.type == type) task]),
      err: Result.err,
    );
  };
}
