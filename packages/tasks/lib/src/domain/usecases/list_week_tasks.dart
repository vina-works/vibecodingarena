import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';
import '../entities/task_week.dart';
import '../repositories/task_repository.dart';
import 'list_tasks.dart';

typedef ListWeekTasks = Future<Result<List<Task>>> Function({
  required String careRecipientId,
  required DateTime now,
});

ListWeekTasks makeListWeekTasks({required TaskRepository repository}) =>
    ({required String careRecipientId, required DateTime now}) async {
      if (careRecipientId.trim().isEmpty) {
        return const Result.err(noCareRecipientError);
      }
      return repository.listTasks(careRecipientId: careRecipientId, week: TaskWeek.range(now));
    };
