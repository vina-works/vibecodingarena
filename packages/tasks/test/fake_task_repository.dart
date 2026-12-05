import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/repositories/task_repository.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakeTaskRepository implements TaskRepository {
  FakeTaskRepository(this.result);

  final Result<List<Task>> result;
  int calls = 0;
  String? lastCareRecipientId;

  @override
  Future<Result<List<Task>>> listTasks({required String careRecipientId}) async {
    calls++;
    lastCareRecipientId = careRecipientId;
    return result;
  }
}
