import 'package:vca_shared/vca_shared.dart';

import '../repositories/recap_repository.dart';

typedef GetRecapDownloadUrl = Future<Result<String>> Function({
  required String storagePath,
});

GetRecapDownloadUrl makeGetRecapDownloadUrl({
  required RecapRepository repository,
}) {
  return ({required String storagePath}) async {
    final cleanPath = storagePath.trim();
    if (cleanPath.isEmpty) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Chemin du fichier PDF manquant.',
        ),
      );
    }
    return repository.getRecapDownloadUrl(storagePath: cleanPath);
  };
}
