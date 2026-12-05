import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';
import '../repositories/task_repository.dart';

const alreadyTakenError = AppError(AppErrorCode.conflict, "Quelqu'un s'occupe déjà de cette tâche.");

const alreadyDoneError = AppError(AppErrorCode.conflict, 'Cette tâche est déjà faite.');

const notSignedInError = AppError(
  AppErrorCode.unauthenticated,
  'Reconnecte-toi pour modifier cette tâche.',
);

typedef TakeTask = Future<Result<Task>> Function(Task task);

/// « Je m'en occupe » : le profil connecté devient responsable et la tâche
/// passe en `pris_en_charge`. Retourne la tâche telle que la base l'a enregistrée.
///
/// [currentUserId] est lu par la composition : le domain ne connaît pas la session.
TakeTask makeTakeTask({
  required TaskRepository repository,
  required String? Function() currentUserId,
}) =>
    (Task task) async {
      if (task.status == TaskStatus.fait) return const Result.err(alreadyDoneError);
      if (task.assignedTo != null) return const Result.err(alreadyTakenError);
      final userId = currentUserId();
      if (userId == null || userId.isEmpty) return const Result.err(notSignedInError);
      return repository.takeTask(taskId: task.id, assigneeId: userId);
    };
