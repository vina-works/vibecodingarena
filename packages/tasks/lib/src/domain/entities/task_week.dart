import 'task.dart';

typedef TaskWeekRange = ({DateTime start, DateTime end});

/// La semaine d'une personne aidée (voir « Semaine » dans le glossaire) : les
/// tâches pas encore faites des 7 jours qui commencent aujourd'hui, rangées
/// selon ce qu'elles attendent du cercle. Calculée, jamais stockée.
class TaskWeek {
  const TaskWeek({this.nobody = const [], this.waiting = const [], this.takenCare = const []});

  /// Les deux bornes sont des minuits locaux, même lors d'un changement d'heure.
  static TaskWeekRange range(DateTime now) {
    final local = now.toLocal();
    return (
      start: DateTime(local.year, local.month, local.day),
      end: DateTime(local.year, local.month, local.day + 7),
    );
  }

  /// [now] vient de l'appelant : le domain ne lit pas l'horloge. Une tâche
  /// d'aujourd'hui reste visible même passé son heure, tant qu'elle n'est pas faite.
  factory TaskWeek.of(List<Task> tasks, {required DateTime now}) {
    final (:start, :end) = range(now);
    final inWeek = [
      for (final task in tasks)
        if (task.dueAt case final due? when task.status != TaskStatus.fait)
          if (!due.toLocal().isBefore(start) && due.toLocal().isBefore(end)) task,
    ]..sort((a, b) => a.dueAt!.compareTo(b.dueAt!));
    List<Task> only(bool Function(TaskStatusIndication) keep) =>
        List.unmodifiable(inWeek.where((t) => keep(t.statusIndication)));
    return TaskWeek(
      nobody: only((i) => i == TaskStatusIndication.nobody),
      waiting: only((i) => i == TaskStatusIndication.waiting),
      // Quelqu'un s'est proposé (`a_faire` avec responsable) ou s'en occupe.
      takenCare: only((i) => i == TaskStatusIndication.toDo || i == TaskStatusIndication.takenCare),
    );
  }

  /// `a_faire` sans responsable : personne n'a encore pris.
  final List<Task> nobody;

  /// `en_attente` : une réponse est attendue.
  final List<Task> waiting;

  /// Quelqu'un s'en occupe ou s'est proposé.
  final List<Task> takenCare;

  bool get isEmpty => nobody.isEmpty && waiting.isEmpty && takenCare.isEmpty;
}
