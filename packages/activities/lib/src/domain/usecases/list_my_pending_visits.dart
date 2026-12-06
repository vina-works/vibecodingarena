import 'package:vca_shared/vca_shared.dart';

import '../entities/pending_visit.dart';
import '../repositories/visit_repository.dart';

typedef ListMyPendingVisits =
    Future<Result<List<PendingVisit>>> Function({
      required String careRecipientId,
    });

/// Les visites proposées par l'utilisateur à cette personne aidée, encore sans
/// réponse et à venir, de la plus proche à la plus lointaine.
ListMyPendingVisits makeListMyPendingVisits({
  required VisitRepository repository,
}) => ({required String careRecipientId}) async {
  if (careRecipientId.isEmpty) {
    return const Result.err(
      AppError(
        AppErrorCode.validation,
        "Choisis d'abord ton proche dans l'onglet Cercle.",
      ),
    );
  }
  final res = await repository.listMyPendingVisits(
    careRecipientId: careRecipientId,
  );
  return res.when(
    ok: (visits) => Result.ok(
      [...visits]..sort((a, b) => a.startsAt.compareTo(b.startsAt)),
    ),
    err: Result.err,
  );
};
