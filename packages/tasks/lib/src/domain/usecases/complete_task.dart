import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';
import '../repositories/task_repository.dart';
import 'take_task.dart';

typedef CompleteTask = Future<Result<Task>> Function(Task task, {String note});

/// « Fait » : la tâche passe en `fait`. La note saisie est enregistrée ;
/// vide, elle ne remplace pas la note déjà posée sur la tâche.
CompleteTask makeCompleteTask({required TaskRepository repository}) =>
    (Task task, {String note = ''}) async {
      if (task.status == TaskStatus.fait) return const Result.err(alreadyDoneError);
      final trimmed = note.trim();
      return repository.completeTask(taskId: task.id, note: trimmed.isEmpty ? null : trimmed);
    };
