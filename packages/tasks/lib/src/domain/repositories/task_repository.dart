import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class TaskRepository {
  /// Tâches de la personne aidée que l'utilisateur a le droit de voir.
  /// La base filtre (RLS) : un membre d'un autre cercle reçoit une liste vide.
  Future<Result<List<Task>>> listTasks({required String careRecipientId});

  /// Pose [assigneeId] comme responsable et passe la tâche en `pris_en_charge`,
  /// seulement si personne ne l'a prise entre-temps et qu'elle n'est pas faite.
  /// Retourne la tâche enregistrée.
  Future<Result<Task>> takeTask({required String taskId, required String assigneeId});

  /// Passe la tâche en `fait`, si elle ne l'est pas déjà. [note] remplace la
  /// note de la tâche ; `null` la laisse telle quelle. Retourne la tâche enregistrée.
  Future<Result<Task>> completeTask({required String taskId, String? note});
}
