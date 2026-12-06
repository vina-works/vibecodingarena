import 'package:vca_shared/vca_shared.dart';

import '../entities/monthly_recap.dart';
import '../repositories/recap_repository.dart';

typedef ListEhpadRecapResidents = Future<Result<List<RecapResident>>> Function({
  required String ehpadId,
});

ListEhpadRecapResidents makeListEhpadRecapResidents({
  required RecapRepository repository,
}) {
  return ({required String ehpadId}) async {
    final cleanId = ehpadId.trim();
    if (cleanId.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Identifiant de structure manquant.',
        ),
      );
    }
    return repository.listEhpadResidents(ehpadId: cleanId);
  };
}
