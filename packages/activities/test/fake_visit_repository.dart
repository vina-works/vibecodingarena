import 'package:vca_activities/src/domain/repositories/visit_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Un appel reçu par [FakeVisitRepository].
typedef ProposedVisit = ({
  String careRecipientId,
  DateTime startsAt,
  DateTime endsAt,
  String message,
  String? location,
});

/// Faux repository en mémoire : il garde les visites proposées. [failure], s'il
/// est donné, est rendu à chaque appel.
class FakeVisitRepository implements VisitRepository {
  FakeVisitRepository({this.failure});

  final AppError? failure;
  final List<ProposedVisit> proposed = [];

  @override
  Future<Result<void>> proposeVisit({
    required String careRecipientId,
    required DateTime startsAt,
    required DateTime endsAt,
    required String message,
    required String? location,
  }) async {
    if (failure != null) return Result.err(failure!);
    proposed.add((
      careRecipientId: careRecipientId,
      startsAt: startsAt,
      endsAt: endsAt,
      message: message,
      location: location,
    ));
    return const Result.ok(null);
  }
}
