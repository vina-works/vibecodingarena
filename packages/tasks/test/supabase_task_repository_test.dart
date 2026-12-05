import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/data/repositories/supabase_task_repository.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';

Map<String, dynamic> _row({String type = 'rdv', String? dueAt}) =>
    {'id': 't-1', 'care_recipient_id': 'proche-1', 'title': 'Cardiologue', 'type': type, 'due_at': dueAt};

// Seule la lecture d'une ligne se teste ici : la requête passe par le réseau,
// et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test('lit une ligne de public.tasks', () {
    final task = taskFromRow(_row(dueAt: '2026-12-09T13:30:00+00:00'));

    expect([task.id, task.careRecipientId, task.title], ['t-1', 'proche-1', 'Cardiologue']);
    expect(task.type, TaskType.rdv);
    expect(task.dueAt, DateTime.utc(2026, 12, 9, 13, 30));
  });

  test('accepte une tâche sans échéance', () {
    expect(taskFromRow(_row(type: 'depense')).dueAt, isNull);
  });

  test('refuse un type inconnu', () {
    expect(() => taskFromRow(_row(type: 'inconnu')), throwsFormatException);
  });
}
