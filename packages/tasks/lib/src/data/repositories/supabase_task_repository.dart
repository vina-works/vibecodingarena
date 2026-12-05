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
          .select(_columns)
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

  /// Les conditions sur `assigned_to` et `status` évitent d'écraser un responsable
  /// posé entre-temps : aucune ligne modifiée veut dire que la tâche n'est plus libre.
  @override
  Future<Result<Task>> takeTask({required String taskId, required String assigneeId}) => _update(
        taskId,
        {'assigned_to': assigneeId, 'status': TaskStatus.prisEnCharge.dbName},
        onlyUnassigned: true,
        nothingChanged: "Quelqu'un vient de la prendre.",
      );

  @override
  Future<Result<Task>> completeTask({required String taskId, String? note}) => _update(
        taskId,
        {'status': TaskStatus.fait.dbName, 'note': ?note},
        nothingChanged: "Cette tâche est déjà faite, ou tu n'y as plus accès.",
      );

  /// N'écrit que `assigned_to`, `status` et `note`, les colonnes que la base laisse
  /// modifier à un membre du cercle. La RLS `tasks_update` cache les autres tâches.
  Future<Result<Task>> _update(
    String taskId,
    Map<String, Object> values, {
    bool onlyUnassigned = false,
    required String nothingChanged,
  }) async {
    try {
      var query = _client
          .from('tasks')
          .update(values)
          .eq('id', taskId)
          .neq('status', TaskStatus.fait.dbName);
      if (onlyUnassigned) query = query.isFilter('assigned_to', null);
      final rows = await query.select(_columns);
      if (rows.isEmpty) return Result.err(AppError(AppErrorCode.conflict, nothingChanged));
      return Result.ok(taskFromRow(rows.first));
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbiddenUpdate : _updateFailed);
    } catch (_) {
      return const Result.err(_updateFailed);
    }
  }
}

const _columns = 'id, care_recipient_id, title, type, due_at, status, amount, assigned_to, note, '
    'assignee:profiles!assigned_to(display_name)';

const _updateFailed =
    AppError(AppErrorCode.unexpected, "La tâche n'a pas pu être enregistrée. Réessaie.");

const _forbiddenUpdate =
    AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de modifier cette tâche.");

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
  final status = TaskStatus.fromDbName(row['status'] as String?);
  if (status == null) {
    throw FormatException('Statut de tâche inconnu : ${row['status']}');
  }
  final dueAt = row['due_at'] as String?;
  return Task(
    id: row['id'] as String,
    careRecipientId: row['care_recipient_id'] as String,
    title: row['title'] as String,
    type: type,
    dueAt: dueAt == null ? null : DateTime.parse(dueAt),
    status: status,
    amount: _amountFromRow(row['amount']),
    assignedTo: row['assigned_to'] as String?,
    assigneeName: _assigneeNameFromRow(row['assignee']),
    note: row['note'] as String? ?? '',
  );
}

/// Le pseudo vient du profil lié par `assigned_to`. La RLS de `profiles` peut
/// cacher ce profil : PostgREST rend alors `null`, et le pseudo reste inconnu.
String? _assigneeNameFromRow(Object? value) => switch (value) {
      final Map<String, dynamic> profile => profile['display_name'] as String?,
      _ => null,
    };

/// `tasks.amount` est un `numeric` : PostgREST le rend en nombre JSON, parfois
/// en texte. Postgres accepte aussi `NaN`, qu'on traite comme un montant inconnu.
double? _amountFromRow(Object? value) {
  final amount = switch (value) {
    null => null,
    final num n => n.toDouble(),
    final String s => double.tryParse(s) ??
        (throw FormatException('Montant illisible : $s')),
    _ => throw FormatException('Montant illisible : $value'),
  };
  return amount != null && amount.isFinite ? amount : null;
}
