import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/vca_tasks.dart';

void main() {
  test("TasksFeature.createTask est l'ajout d'une tâche, joignable par l'API publique", () async {
    // Le client n'appelle jamais le réseau ici : sans session, l'ajout est refusé avant.
    final feature = TasksFeature(SupabaseClient('https://example.test', 'cle-publishable-de-test'));
    final CreateTask createTask = feature.createTask;

    final result = await createTask(
        careRecipientId: 'proche-1', title: 'Taxi', type: TaskType.depense, amount: 12);

    expect((result as Err).error.code, AppErrorCode.unauthenticated);
  });
}
