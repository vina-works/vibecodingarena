import 'package:vca_shared/vca_shared.dart';

import '../repositories/task_repository.dart';

typedef CanSeeEquityCounter = Future<Result<bool>> Function(String careRecipientId);

/// Vrai quand le profil connecté peut voir le compteur d'équité de la personne
/// aidée : il en est l'aidant principal. Ne lit ni les tâches ni les membres :
/// le planning s'en sert pour décider d'afficher la vue Équité, que
/// `GetEquityCounter` calcule seulement à son ouverture.
///
/// Comme pour le compteur, c'est un choix d'affichage, pas une barrière.
/// [currentUserId] vient de la composition : le domain ne connaît pas la session.
CanSeeEquityCounter makeCanSeeEquityCounter({
  required TaskRepository repository,
  required String? Function() currentUserId,
}) =>
    (String careRecipientId) async {
      final userId = currentUserId();
      if (userId == null || userId.isEmpty) return const Result.ok(false);
      return repository.isPrincipal(careRecipientId: careRecipientId, profileId: userId);
    };
