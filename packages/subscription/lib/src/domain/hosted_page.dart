import 'package:vca_shared/vca_shared.dart';

import 'url_opener.dart';

const _notOpened = AppError(AppErrorCode.unexpected, "Le navigateur n'a pas pu s'ouvrir. Réessaie.");
const _badUrl = AppError(AppErrorCode.unexpected, "La page de paiement n'a pas pu s'ouvrir. Réessaie plus tard.");

/// Ouvre dans le navigateur la page Stripe dont le repository a rendu l'adresse [url].
/// Seule une page https avec un nom d'hôte part : l'adresse vient d'un serveur, jamais d'un
/// schéma à laisser ouvrir tel quel (`javascript:`, `http:`).
Future<Result<void>> openHostedPage(Result<Uri> url, UrlOpener opener) async {
  final Uri target;
  switch (url) {
    case Err(:final error):
      return Result.err(error);
    case Ok(:final value):
      target = value;
  }
  if (target.scheme != 'https' || target.host.isEmpty) return const Result.err(_badUrl);
  return await opener.open(target) ? const Result.ok(null) : const Result.err(_notOpened);
}
