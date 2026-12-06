import 'package:vca_shared/vca_shared.dart';

import '../entities/ehpad_resident.dart';
import '../repositories/journal_repository.dart';

typedef ListEhpadResidents = Future<Result<List<EhpadResident>>> Function({
  required String ehpadId,
});

/// Liste les résidents rattachés à un EHPAD.
ListEhpadResidents makeListEhpadResidents({
  required JournalRepository repository,
}) {
  return ({required String ehpadId}) async {
    if (ehpadId.trim().isEmpty) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Structure EHPAD introuvable.'),
      );
    }
    return repository.listEhpadResidents(ehpadId: ehpadId.trim());
  };
}
