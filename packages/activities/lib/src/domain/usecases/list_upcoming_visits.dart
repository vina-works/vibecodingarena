import 'package:vca_shared/vca_shared.dart';

import '../entities/upcoming_visit.dart';
import '../repositories/upcoming_visits_repository.dart';

typedef ListUpcomingVisits =
    Future<Result<List<UpcomingVisit>>> Function({
      required String careRecipientId,
    });

ListUpcomingVisits makeListUpcomingVisits({
  required UpcomingVisitsRepository repository,
}) => ({required String careRecipientId}) async {
  final trimmed = careRecipientId.trim();
  if (trimmed.isEmpty) {
    return const Result.err(
      AppError(
        AppErrorCode.validation,
        "Votre compte n'est pas encore relié à votre fiche.",
      ),
    );
  }
  return repository.upcomingVisits(careRecipientId: trimmed);
};
