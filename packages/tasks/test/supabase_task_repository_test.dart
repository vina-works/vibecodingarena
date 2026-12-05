import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/data/repositories/supabase_task_repository.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';

// Seule la lecture d'une ligne se teste ici : la requête elle-même passe par
// le réseau, et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test('lit une ligne de public.tasks', () {
    final task = taskFromRow({
      'id': 't-1',
      'care_recipient_id': 'proche-1',
      'title': 'Cardiologue',
      'type': 'rdv',
      'due_at': '2026-12-09T13:30:00+00:00',
    });

    expect(task.id, 't-1');
    expect(task.careRecipientId, 'proche-1');
    expect(task.title, 'Cardiologue');
    expect(task.type, TaskType.rdv);
    expect(task.dueAt, DateTime.utc(2026, 12, 9, 13, 30));
  });

  test('accepte une tâche sans échéance', () {
    final task = taskFromRow({
      'id': 't-2',
      'care_recipient_id': 'proche-1',
      'title': 'Rembourser le taxi',
      'type': 'depense',
      'due_at': null,
    });

    expect(task.dueAt, isNull);
  });

  test('refuse un type inconnu', () {
    expect(
      () => taskFromRow({
        'id': 't-3',
        'care_recipient_id': 'proche-1',
        'title': 'Quelque chose',
        'type': 'inconnu',
        'due_at': null,
      }),
      throwsFormatException,
    );
  });
}
