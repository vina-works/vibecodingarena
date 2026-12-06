/// Les phrases de l'authentification qui s'adressent à la personne par un
/// « tu » ou un « te » : un seul jeu par app, choisi à la composition.
///
/// Le tutoiement ([tutoiement]) est celui du produit. Une app dont le public se
/// vouvoie (l'app Aîné) fournit son propre jeu. Les autres phrases de la
/// feature, sans pronom, ne changent jamais et restent dans le code.
/// Tous les champs sont obligatoires : un nouveau champ casse la compilation
/// des apps qui ont leur propre jeu, au lieu de les laisser tutoyer sans bruit.
class AuthTexts {
  const AuthTexts({
    required this.passwordRequired,
    required this.confirmEmailFirst,
    required this.signInFailed,
    required this.unexpectedError,
    required this.tooManyRequests,
    required this.samePassword,
    required this.recoverySessionExpired,
    required this.linkFailed,
    required this.forgotPrompt,
    required this.accountCreated,
  });

  /// Le jeu par défaut, au tutoiement.
  static const tutoiement = AuthTexts(
    passwordRequired: 'Saisis ton mot de passe.',
    confirmEmailFirst: 'Confirme ton adresse e-mail avant de te connecter.',
    signInFailed: 'Connexion impossible, réessaie.',
    unexpectedError: 'Une erreur est survenue, réessaie.',
    tooManyRequests:
        'Trop de demandes. Patiente quelques minutes avant de réessayer.',
    samePassword: "Choisis un mot de passe différent de l'ancien.",
    recoverySessionExpired:
        'Le lien a expiré. Redemande un e-mail de récupération.',
    linkFailed:
        'Ce lien a expiré ou a déjà servi. '
        'Redemande-en un avec « Mot de passe oublié ? ».',
    forgotPrompt:
        'Saisis ton adresse e-mail. Tu recevras un lien pour choisir '
        'un nouveau mot de passe.',
    accountCreated:
        'Compte créé. Confirme ton adresse e-mail pour te connecter.',
  );

  /// Connexion avec un mot de passe vide.
  final String passwordRequired;

  /// Connexion refusée parce que l'adresse n'est pas encore confirmée.
  final String confirmEmailFirst;

  /// Connexion refusée sans cause connue.
  final String signInFailed;

  /// Panne imprévue (réseau, base).
  final String unexpectedError;

  /// Trop d'e-mails de récupération demandés.
  final String tooManyRequests;

  /// Nouveau mot de passe identique à l'ancien.
  final String samePassword;

  /// Session de récupération disparue avant le choix du mot de passe.
  final String recoverySessionExpired;

  /// Lien reçu par e-mail expiré ou déjà utilisé.
  final String linkFailed;

  /// Explication du mode « Mot de passe oublié ».
  final String forgotPrompt;

  /// Inscription faite, adresse à confirmer.
  final String accountCreated;
}
