import 'package:vca_shared/vca_shared.dart';

import '../entities/monthly_recap.dart';
import '../repositories/recap_repository.dart';

typedef ListMonthlyRecaps = Future<Result<List<MonthlyRecap>>> Function({
  required String careRecipientId,
});

ListMonthlyRecaps makeListMonthlyRecaps({
  required RecapRepository repository,
}) {
  return ({required String careRecipientId}) async {
    final cleanId = careRecipientId.trim();
    if (cleanId.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Choisis une personne aidée pour voir ses Carnets du mois.',
        ),
      );
    }
    return repository.listMonthlyRecaps(careRecipientId: cleanId);
  };
}
