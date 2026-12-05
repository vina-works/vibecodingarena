import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';

Task _task(TaskStatus status, {String? assignedTo}) => Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Cardiologue',
      type: TaskType.rdv,
      dueAt: null,
      status: status,
      assignedTo: assignedTo,
    );

void main() {
  const expected = {
    (TaskStatus.aFaire, false): TaskStatusIndication.nobody,
    (TaskStatus.aFaire, true): TaskStatusIndication.toDo,
    (TaskStatus.enAttente, false): TaskStatusIndication.waiting,
    (TaskStatus.enAttente, true): TaskStatusIndication.waiting,
    (TaskStatus.prisEnCharge, false): TaskStatusIndication.takenCare,
    (TaskStatus.prisEnCharge, true): TaskStatusIndication.takenCare,
    (TaskStatus.fait, false): TaskStatusIndication.done,
    (TaskStatus.fait, true): TaskStatusIndication.done,
  };

  for (final MapEntry(key: (status, assigned), value: indication) in expected.entries) {
    test('${status.dbName} ${assigned ? 'avec' : 'sans'} responsable donne ${indication.name}', () {
      final task = _task(status, assignedTo: assigned ? 'profil-1' : null);
      expect(task.statusIndication, indication);
    });
  }

  test('couvre tous les statuts, avec et sans responsable', () {
    expect(expected.length, TaskStatus.values.length * 2);
  });
}
