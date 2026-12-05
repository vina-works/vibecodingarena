import 'package:vca_shared/vca_shared.dart';

/// L'erreur rendue quand l'activité est déjà proposée à ce proche : la base
/// n'accepte qu'une inscription par activité et par personne aidée.
const alreadyProposedError =
    AppError(AppErrorCode.conflict, 'Tu as déjà proposé cette activité à ton proche.');

/// Contrat que la couche data doit implémenter pour les inscriptions
/// (voir « Inscription » dans le glossaire).
abstract interface class RegistrationRepository {
  /// Crée une inscription `proposee` au nom du profil connecté.
  /// Rend [alreadyProposedError] si une inscription existe déjà pour ce couple.
  Future<Result<void>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  });
}
