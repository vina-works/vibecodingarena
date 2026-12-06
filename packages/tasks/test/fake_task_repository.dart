import 'dart:async';

import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/entities/task_week.dart';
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
  Future<Result<List<Task>>> listTasks({required String careRecipientId, TaskWeekRange? week}) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    return result;
  }

  /// Rendue par [listDoneTasks] ; null : les tâches `fait` de [result], sans dates.
  Result<List<DoneTask>>? doneTasks;

  /// La période demandée au dernier [listDoneTasks].
  (DateTime?, DateTime?)? lastDoneRange;

  @override
  Future<Result<List<DoneTask>>> listDoneTasks(
      {required String careRecipientId, DateTime? from, DateTime? to}) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    lastDoneRange = (from, to);
    return doneTasks ??
        switch (result) {
          Ok(:final value) => Result.ok([
              for (final t in value)
                if (t.status == TaskStatus.fait)
                  DoneTask(type: t.type, amount: t.amount, assignedTo: t.assignedTo,
                      paidBy: t.paidBy, dueAt: t.dueAt),
            ]),
          Err(:final error) => Result.err(error),
        };
  }

  @override
  Future<Result<Task>> takeTask({required String taskId, required String assigneeId}) =>
      _update(taskId, TaskStatus.prisEnCharge, assignedTo: assigneeId);

  String? lastPaidBy;
  String? lastAssigneeId;

  /// Comme la vraie base : [assigneeId] n'écrase pas un responsable déjà posé.
  @override
  Future<Result<Task>> completeTask(
      {required String taskId, String? note, String? paidBy, String? assigneeId}) {
    lastNote = note;
    lastPaidBy = paidBy;
    lastAssigneeId = assigneeId;
    return _update(taskId, TaskStatus.fait, note: note, paidBy: paidBy, assignedTo: assigneeId);
  }

  /// Rendue par [listPayers] : par défaut, le profil `moi` et Mia.
  Result<List<Payer>> payers = const Result.ok([
    Payer(profileId: 'moi', displayName: 'Moi'),
    Payer(profileId: 'profil-mia', displayName: 'Mia'),
  ]);
  int payerLoads = 0;

  /// Le pseudo que la base rendrait par la jointure sur `paid_by` ou `assigned_to`.
  String? _payerName(String profileId) => switch (payers) {
        Ok(:final value) => value.where((p) => p.profileId == profileId).firstOrNull?.displayName,
        _ => null,
      };

  @override
  Future<Result<List<Payer>>> listPayers({required String careRecipientId}) async {
    payerLoads++;
    lastCareRecipientId = careRecipientId;
    return payers;
  }

  /// Les profils principaux du cercle, pour [isPrincipal]. Personne par défaut.
  Set<String> principals = {};

  /// Rendue par [isPrincipal] à la place de la réponse.
  AppError? principalError;
  (String, String)? lastPrincipalCheck;

  @override
  Future<Result<bool>> isPrincipal({required String careRecipientId, required String profileId}) async {
    lastPrincipalCheck = (careRecipientId, profileId);
    if (principalError case final error?) return Result.err(error);
    return Result.ok(principals.contains(profileId));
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

  Future<Result<Task>> _update(String id, TaskStatus status,
      {String? assignedTo, String? note, String? paidBy}) async {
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
      assignedTo: t.assignedTo ?? assignedTo,
      assigneeName: t.assignedTo != null || assignedTo == null
          ? t.assigneeName
          : _payerName(assignedTo),
      note: note ?? t.note,
      paidBy: paidBy ?? t.paidBy,
      payerName: paidBy == null ? t.payerName : _payerName(paidBy),
    );
    result = Result.ok(tasks);
    return Result.ok(tasks[i]);
  }
}
