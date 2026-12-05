import 'package:vca_shared/vca_shared.dart';

import '../entities/task.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class TaskRepository {
  /// Tâches de la personne aidée que l'utilisateur a le droit de voir.
  /// La base filtre (RLS) : un membre d'un autre cercle reçoit une liste vide.
  Future<Result<List<Task>>> listTasks({required String careRecipientId});
}
