import 'dart:async';

import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/repositories/task_repository.dart';

/// Une tâche « Cardiologue » sans échéance, pour les tests de prise en charge.
Task cardiologue({TaskStatus status = TaskStatus.aFaire, String? assignedTo, String note = ''}) =>
    Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Cardiologue',
      type: TaskType.rdv,
      dueAt: null,
      status: status,
      assignedTo: assignedTo,
      note: note,
    );

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
/// Une mise à jour réussie change la tâche dans [result], comme la vraie base.
class FakeTaskRepository implements TaskRepository {
  FakeTaskRepository(this.result);

  Result<List<Task>> result;
  int calls = 0;
  String? lastCareRecipientId;

  /// Rendue par [takeTask] et [completeTask] à la place d'une mise à jour.
  AppError? updateError;

  /// Tant qu'il n'est pas complété, [takeTask] et [completeTask] restent en attente.
  Completer<void>? gate;
  int updates = 0;
  String? lastNote;

  @override
  Future<Result<List<Task>>> listTasks({required String careRecipientId}) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    return result;
  }

  @override
  Future<Result<Task>> takeTask({required String taskId, required String assigneeId}) =>
      _update(taskId, TaskStatus.prisEnCharge, assignedTo: assigneeId);

  @override
  Future<Result<Task>> completeTask({required String taskId, String? note}) {
    lastNote = note;
    return _update(taskId, TaskStatus.fait, note: note);
  }

  /// Rendue par [createTask] à la place d'un ajout.
  AppError? createError;
  int creations = 0;
  String? lastCreatedBy;

  /// Ajoute la tâche en fin de liste, sans trier : c'est au planning de la ranger.
  @override
  Future<Result<Task>> createTask({required String careRecipientId, required String title,
      required TaskType type, DateTime? dueAt, required String note, double? amount,
      required String createdBy}) async {
    creations++;
    lastCreatedBy = createdBy;
    if (createError case final error?) return Result.err(error);
    final task = Task(id: 'cree-$creations', careRecipientId: careRecipientId, title: title,
        type: type, dueAt: dueAt, amount: amount, note: note);
    result = Result.ok([...(result as Ok<List<Task>>).value, task]);
    return Result.ok(task);
  }

  Future<Result<Task>> _update(String id, TaskStatus status, {String? assignedTo, String? note}) async {
    updates++;
    await gate?.future;
    if (updateError case final error?) return Result.err(error);
    final tasks = [...(result as Ok<List<Task>>).value];
    final i = tasks.indexWhere((t) => t.id == id);
    final t = tasks[i];
    tasks[i] = Task(
      id: t.id,
      careRecipientId: t.careRecipientId,
      title: t.title,
      type: t.type,
      dueAt: t.dueAt,
      status: status,
      amount: t.amount,
      assignedTo: assignedTo ?? t.assignedTo,
      assigneeName: t.assigneeName,
      note: note ?? t.note,
    );
    result = Result.ok(tasks);
    return Result.ok(tasks[i]);
  }
}
