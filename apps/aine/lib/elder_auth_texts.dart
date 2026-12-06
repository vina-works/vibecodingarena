import 'package:vca_auth/vca_auth.dart';

/// Les phrases de connexion de l'app Aîné, dites à « vous ». Le package auth
/// les écrit au tutoiement pour les aidants : seule cette app les remplace.
const elderAuthTexts = AuthTexts(
  passwordRequired: 'Saisissez votre mot de passe.',
  confirmEmailFirst: 'Confirmez votre adresse e-mail avant de vous connecter.',
  signInFailed: 'Connexion impossible, réessayez.',
  unexpectedError: 'Une erreur est survenue, réessayez.',
  tooManyRequests:
      'Trop de demandes. Patientez quelques minutes avant de réessayer.',
  samePassword: "Choisissez un mot de passe différent de l'ancien.",
  recoverySessionExpired:
      'Le lien a expiré. Redemandez un e-mail de récupération.',
  linkFailed:
      'Ce lien a expiré ou a déjà servi. '
      'Redemandez-en un avec « Mot de passe oublié ? ».',
  forgotPrompt:
      'Saisissez votre adresse e-mail. Vous recevrez un lien pour '
      'choisir un nouveau mot de passe.',
  accountCreated:
      'Compte créé. Confirmez votre adresse e-mail pour vous '
      'connecter.',
);
