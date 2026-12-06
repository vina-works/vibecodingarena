import 'package:vca_shared/vca_shared.dart';

/// Phrase quand la session de la personne aidée n'est plus valable.
const sessionExpiredMessage = 'Votre session a expiré. Reconnectez-vous.';

/// Le message d'une erreur venue d'un package partagé avec les aidants, dit à
/// « vous ». Ces packages écrivent leurs messages au tutoiement : on ne les
/// montre jamais tels quels dans l'app Aîné. Seule une session expirée garde sa
/// propre phrase, parce que la personne a alors un geste à faire ; le reste
/// devient [fallback], propre à l'écran.
String elderErrorMessage(AppError error, {required String fallback}) =>
    error.code == AppErrorCode.unauthenticated
    ? sessionExpiredMessage
    : fallback;
