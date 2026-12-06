import 'package:vca_shared/vca_shared.dart';

import '../entities/equity_counter.dart';
import '../repositories/task_repository.dart';

/// Rend `Ok(null)` hors connexion. Sans [period], compte toutes les tâches faites.
typedef GetEquityCounter = Future<Result<EquityCounter?>> Function(String careRecipientId,
    {EquityPeriod? period});

/// Le compteur d'équité du cercle de la personne aidée, pour tout membre du
/// cercle (choix d'Antoine, 6 décembre 2026 : l'équité se voit à plusieurs).
/// Les membres sont ceux qui peuvent être payeur ([TaskRepository.listPayers]) :
/// le même cercle que celui qui fait les tâches et paie les dépenses. Tout
/// membre lit déjà ces tâches (RLS `tasks_select`) : rien ne s'ouvre en base.
/// [currentUserId] vient de la composition : le domain ne connaît pas la session.
GetEquityCounter makeGetEquityCounter({
  required TaskRepository repository,
  required String? Function() currentUserId,
}) =>
    (String careRecipientId, {EquityPeriod? period}) async {
      final userId = currentUserId();
      if (userId == null || userId.isEmpty) return const Result.ok(null);
      final (members, tasks) = await (
        repository.listPayers(careRecipientId: careRecipientId),
        repository.listDoneTasks(
            careRecipientId: careRecipientId, from: period?.start, to: period?.end),
      ).wait;
      return switch ((members, tasks)) {
        (Err(:final error), _) || (_, Err(:final error)) => Result.err(error),
        (Ok(value: final m), Ok(value: final t)) => Result.ok(EquityCounter.of(members: m, tasks: t)),
      };
    };
