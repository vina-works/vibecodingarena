import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/task.dart';
import '../../domain/repositories/task_repository.dart';

class SupabaseTaskRepository implements TaskRepository {
  SupabaseTaskRepository(this._client);

  final SupabaseClient _client;

  /// La RLS (`tasks_select`) ne laisse passer que les tâches d'un cercle dont
  /// l'utilisateur est membre : le filtre ci-dessous choisit la personne aidée,
  /// il ne protège rien.
  @override
  Future<Result<List<Task>>> listTasks({required String careRecipientId}) async {
    try {
      final rows = await _client
          .from('tasks')
          .select('id, care_recipient_id, title, type, due_at')
          .eq('care_recipient_id', careRecipientId)
          .order('due_at', ascending: true, nullsFirst: false);
      return Result.ok([for (final row in rows) taskFromRow(row)]);
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        return const Result.err(
          AppError(AppErrorCode.forbidden, "Tu n'as pas accès à ce planning."),
        );
      }
      return const Result.err(_unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }
}

const _unexpected = AppError(
  AppErrorCode.unexpected,
  "Le planning n'a pas pu se charger. Réessaie.",
);

/// Transforme une ligne de `public.tasks` en [Task]. Lève une [FormatException]
/// sur une ligne illisible : [SupabaseTaskRepository.listTasks] la change en erreur.
Task taskFromRow(Map<String, dynamic> row) {
  final type = TaskType.fromName(row['type'] as String?);
  if (type == null) {
    throw FormatException('Type de tâche inconnu : ${row['type']}');
  }
  final dueAt = row['due_at'] as String?;
  return Task(
    id: row['id'] as String,
    careRecipientId: row['care_recipient_id'] as String,
    title: row['title'] as String,
    type: type,
    dueAt: dueAt == null ? null : DateTime.parse(dueAt),
  );
}
