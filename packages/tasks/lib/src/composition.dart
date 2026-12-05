import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_task_repository.dart';
import 'domain/usecases/list_tasks.dart';
import 'domain/usecases/list_tasks_of_type.dart';
import 'presentation/tasks_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class TasksFeature {
  TasksFeature(this.client);

  final SupabaseClient client;

  late final _repository = SupabaseTaskRepository(client);
  late final ListTasks _listTasks = makeListTasks(repository: _repository);
  late final ListTasksOfType _listTasksOfType = makeListTasksOfType(repository: _repository);

  Widget page({required String? careRecipientId}) => TasksPage(
        careRecipientId: careRecipientId,
        listTasks: _listTasks,
        listTasksOfType: _listTasksOfType,
        currentUserId: () => client.auth.currentUser?.id,
      );
}
