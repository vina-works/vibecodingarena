import 'package:vca_shared/vca_shared.dart';

import '../entities/monthly_recap.dart';
import '../repositories/recap_repository.dart';

typedef GenerateMonthlyRecap = Future<Result<MonthlyRecap>> Function({
  required String careRecipientId,
  required String periodMonth,
});

GenerateMonthlyRecap makeGenerateMonthlyRecap({
  required RecapRepository repository,
}) {
  return ({
    required String careRecipientId,
    required String periodMonth,
  }) async {
    final cleanId = careRecipientId.trim();
    if (cleanId.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Choisis une personne aidée avant de générer son Carnet du mois.',
        ),
      );
    }
    final cleanMonth = periodMonth.trim();
    if (!isValidPeriodMonth(cleanMonth)) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Choisis un mois valide au format AAAA-MM.',
        ),
      );
    }
    return repository.generateMonthlyRecap(
      careRecipientId: cleanId,
      periodMonth: cleanMonth,
    );
  };
}
