import 'package:vca_shared/vca_shared.dart';

import '../entities/equity_counter.dart';
import '../repositories/task_repository.dart';

/// Rend `Ok(null)` quand le profil connecté n'a pas à voir le compteur.
typedef GetEquityCounter = Future<Result<EquityCounter?>> Function(String careRecipientId);

/// Le compteur d'équité du cercle de la personne aidée, réservé à son aidant
/// principal. Les membres sont ceux qui peuvent être payeur ([TaskRepository.listPayers]) :
/// le même cercle que celui qui fait les tâches et paie les dépenses.
///
/// Réserver le compteur au principal est un choix d'affichage, pas une barrière :
/// tout membre du cercle lit déjà ces tâches (RLS `tasks_select`).
/// [currentUserId] vient de la composition : le domain ne connaît pas la session.
GetEquityCounter makeGetEquityCounter({
  required TaskRepository repository,
  required String? Function() currentUserId,
}) =>
    (String careRecipientId) async {
      final userId = currentUserId();
      if (userId == null || userId.isEmpty) return const Result.ok(null);
      final principal =
          await repository.isPrincipal(careRecipientId: careRecipientId, profileId: userId);
      if (principal case Err(:final error)) return Result.err(error);
      if (principal case Ok(value: false)) return const Result.ok(null);
      final (members, tasks) = await (
        repository.listPayers(careRecipientId: careRecipientId),
        repository.listTasks(careRecipientId: careRecipientId),
      ).wait;
      return switch ((members, tasks)) {
        (Err(:final error), _) || (_, Err(:final error)) => Result.err(error),
        (Ok(value: final m), Ok(value: final t)) => Result.ok(EquityCounter.of(members: m, tasks: t)),
      };
    };
