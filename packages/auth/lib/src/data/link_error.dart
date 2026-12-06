import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:vca_shared/vca_shared.dart';
import '../domain/auth_texts.dart';

/// Traduit l'erreur levée à l'ouverture d'un lien d'e-mail (récupération,
/// confirmation) en erreur affichable. Retourne `null` pour toute autre erreur
/// d'authentification, par exemple un jeton de session qui ne se renouvelle pas :
/// celles-là ne concernent pas un lien et ne doivent pas s'afficher ainsi.
AppError? appErrorFromLinkFailure(
  Object error, {
  AuthTexts texts = AuthTexts.tutoiement,
}) {
  if (error is! AuthException) return null;
  final isLinkFailure =
      error.code == 'access_denied' || error.statusCode == 'otp_expired';
  if (!isLinkFailure) return null;
  return AppError(AppErrorCode.unauthenticated, texts.linkFailed);
}
