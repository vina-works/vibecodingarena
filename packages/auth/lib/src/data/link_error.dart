import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:vca_shared/vca_shared.dart';

/// Message affiché quand un lien reçu par e-mail ne marche plus.
const linkFailedMessage = 'Ce lien a expiré ou a déjà servi. '
    'Redemande-en un avec « Mot de passe oublié ? ».';

/// Traduit l'erreur levée à l'ouverture d'un lien d'e-mail (récupération,
/// confirmation) en erreur affichable. Retourne `null` pour toute autre erreur
/// d'authentification, par exemple un jeton de session qui ne se renouvelle pas :
/// celles-là ne concernent pas un lien et ne doivent pas s'afficher ainsi.
AppError? appErrorFromLinkFailure(Object error) {
  if (error is! AuthException) return null;
  final isLinkFailure =
      error.code == 'access_denied' || error.statusCode == 'otp_expired';
  if (!isLinkFailure) return null;
  return const AppError(AppErrorCode.unauthenticated, linkFailedMessage);
}
