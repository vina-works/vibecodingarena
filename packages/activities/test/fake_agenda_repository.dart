import 'package:vca_activities/src/domain/entities/agenda_entry.dart';
import 'package:vca_activities/src/domain/repositories/agenda_repository.dart';
import 'package:vca_shared/vca_shared.dart';

class AgendaQuery {
  const AgendaQuery(this.careRecipientId, this.endsAfter, this.startsBefore);

  final String careRecipientId;
  final DateTime? endsAfter;
  final DateTime? startsBefore;
}

class FakeAgendaRepository implements AgendaRepository {
  FakeAgendaRepository({this.entries = const [], this.error});

  final List<AgendaEntry> entries;
  final AppError? error;
  final List<AgendaQuery> queries = [];

  @override
  Future<Result<List<AgendaEntry>>> acceptedEntries({
    required String careRecipientId,
    DateTime? endsAfter,
    DateTime? startsBefore,
  }) async {
    queries.add(AgendaQuery(careRecipientId, endsAfter, startsBefore));
    final failure = error;
    if (failure != null) return Result.err(failure);
    return Result.ok(entries);
  }
}
