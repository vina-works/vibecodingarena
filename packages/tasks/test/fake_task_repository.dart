import 'dart:async';

import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/repositories/task_repository.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
///
/// Une prise en charge ou un « Fait » réussi modifie la tâche dans [result] :
/// le planning rechargé la montre alors à jour, comme la vraie base.
class FakeTaskRepository implements TaskRepository {
  FakeTaskRepository(this.result);

  Result<List<Task>> result;
  int calls = 0;
  String? lastCareRecipientId;

  /// Erreur rendue par [takeTask] et [completeTask] à la place d'une mise à jour.
  AppError? updateError;

  /// Tant qu'il n'est pas complété, [takeTask] et [completeTask] restent en attente.
  Completer<void>? gate;

  int updates = 0;
  String? lastAssigneeId;
  String? lastNote;

  @override
  Future<Result<List<Task>>> listTasks({required String careRecipientId}) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    return result;
  }

  @override
  Future<Result<Task>> takeTask({required String taskId, required String assigneeId}) {
    lastAssigneeId = assigneeId;
    return _update(taskId, (t) => _copy(t, status: TaskStatus.prisEnCharge, assignedTo: assigneeId));
  }

  @override
  Future<Result<Task>> completeTask({required String taskId, String? note}) {
    lastNote = note;
    return _update(taskId, (t) => _copy(t, status: TaskStatus.fait, note: note ?? t.note));
  }

  Future<Result<Task>> _update(String taskId, Task Function(Task) change) async {
    updates++;
    await gate?.future;
    final error = updateError;
    if (error != null) return Result.err(error);
    final tasks = switch (result) {
      Ok(:final value) => value,
      Err() => const <Task>[],
    };
    final index = tasks.indexWhere((t) => t.id == taskId);
    if (index < 0) {
      return const Result.err(AppError(AppErrorCode.notFound, 'Tâche introuvable.'));
    }
    final updated = change(tasks[index]);
    result = Result.ok([...tasks]..[index] = updated);
    return Result.ok(updated);
  }
}

Task _copy(Task t, {TaskStatus? status, String? assignedTo, String? note}) => Task(
      id: t.id,
      careRecipientId: t.careRecipientId,
      title: t.title,
      type: t.type,
      dueAt: t.dueAt,
      status: status ?? t.status,
      amount: t.amount,
      assignedTo: assignedTo ?? t.assignedTo,
      assigneeName: t.assigneeName,
      note: note ?? t.note,
    );
