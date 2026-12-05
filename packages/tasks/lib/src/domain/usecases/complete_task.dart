import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';
import '../repositories/task_repository.dart';
import 'take_task.dart';

typedef CompleteTask = Future<Result<Task>> Function(Task task, {String note, String? paidBy});

/// « Fait » : la tâche passe en `fait`. La note saisie est enregistrée ;
/// vide, elle ne remplace pas la note déjà posée sur la tâche.
///
/// Une dépense enregistre aussi son payeur : [paidBy], ou le profil connecté
/// quand rien n'est choisi. Les autres types de tâche n'ont pas de payeur.
/// [currentUserId] vient de la composition : le domain ne connaît pas la session.
CompleteTask makeCompleteTask({
  required TaskRepository repository,
  required String? Function() currentUserId,
}) =>
    (Task task, {String note = '', String? paidBy}) async {
      if (task.status == TaskStatus.fait) return const Result.err(alreadyDoneError);
      String? payer;
      if (task.type == TaskType.depense) {
        payer = (paidBy == null || paidBy.isEmpty) ? currentUserId() : paidBy;
        if (payer == null || payer.isEmpty) return const Result.err(notSignedInError);
      }
      final trimmed = note.trim();
      return repository.completeTask(
        taskId: task.id,
        note: trimmed.isEmpty ? null : trimmed,
        paidBy: payer,
      );
    };
