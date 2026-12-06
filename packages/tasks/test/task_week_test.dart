import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/entities/task_week.dart';

Task _task(
  String id,
  DateTime? dueAt, {
  TaskStatus status = TaskStatus.aFaire,
  String? assignedTo,
}) => Task(
  id: id,
  careRecipientId: 'proche-1',
  title: id,
  type: TaskType.course,
  dueAt: dueAt,
  status: status,
  assignedTo: assignedTo,
);

void main() {
  // Samedi 5 décembre 2026, 15 h : la semaine court jusqu'au vendredi 11 inclus.
  final now = DateTime(2026, 12, 5, 15);

  test('range les tâches des 7 jours qui viennent en trois groupes, par échéance', () {
    final week = TaskWeek.of([
      _task('coiffeur', DateTime(2026, 12, 11, 9, 30)),
      _task('pharmacie', DateTime(2026, 12, 10, 10)),
      _task('dejeuner', DateTime(2026, 12, 6, 12), status: TaskStatus.enAttente),
      _task('courses', DateTime(2026, 12, 8), status: TaskStatus.prisEnCharge, assignedTo: 'a'),
      _task('appel', DateTime(2026, 12, 7), assignedTo: 'b'),
    ], now: now);

    expect(week.nobody.map((t) => t.id), ['pharmacie', 'coiffeur']);
    expect(week.waiting.map((t) => t.id), ['dejeuner']);
    expect(week.takenCare.map((t) => t.id), ['appel', 'courses']);
    expect(week.isEmpty, isFalse);
  });

  test("garde ce qui reste à faire aujourd'hui, même passé l'heure", () {
    final week = TaskWeek.of([_task('matin', DateTime(2026, 12, 5, 8))], now: now);

    expect(week.nobody.map((t) => t.id), ['matin']);
  });

  test("laisse de côté le fait, le sans date, l'avant-hier et l'après-semaine", () {
    final week = TaskWeek.of([
      _task('fait', DateTime(2026, 12, 6), status: TaskStatus.fait, assignedTo: 'a'),
      _task('sans-date', null),
      _task('hier', DateTime(2026, 12, 4, 23, 59)),
      _task('samedi-suivant', DateTime(2026, 12, 12)),
    ], now: now);

    expect(week.isEmpty, isTrue);
  });
}
