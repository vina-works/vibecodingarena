import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_task_repository.dart';
import 'domain/usecases/can_see_equity_counter.dart';
import 'domain/usecases/complete_task.dart';
import 'domain/usecases/create_task.dart';
import 'domain/usecases/get_equity_counter.dart';
import 'domain/usecases/list_payers.dart';
import 'domain/usecases/list_tasks.dart';
import 'domain/usecases/list_tasks_of_type.dart';
import 'domain/usecases/list_week_tasks.dart';
import 'domain/usecases/take_task.dart';
import 'presentation/equity_page.dart';
import 'presentation/tasks_page.dart';
import 'presentation/week_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class TasksFeature {
  TasksFeature(this.client);

  final SupabaseClient client;

  late final _repository = SupabaseTaskRepository(client);
  late final ListTasks _listTasks = makeListTasks(repository: _repository);
  late final ListWeekTasks _listWeekTasks = makeListWeekTasks(repository: _repository);
  late final ListTasksOfType _listTasksOfType = makeListTasksOfType(repository: _repository);

  /// Le profil connecté se lit ici, au moment de l'action : ni le domain ni
  /// l'écran ne connaissent la session Supabase.
  late final TakeTask _takeTask =
      makeTakeTask(repository: _repository, currentUserId: () => client.auth.currentUser?.id);
  late final CompleteTask _completeTask =
      makeCompleteTask(repository: _repository, currentUserId: () => client.auth.currentUser?.id);
  late final ListPayers _listPayers = makeListPayers(repository: _repository);
  late final CreateTask _createTask =
      makeCreateTask(repository: _repository, currentUserId: () => client.auth.currentUser?.id);
  late final GetEquityCounter _getEquityCounter =
      makeGetEquityCounter(repository: _repository, currentUserId: () => client.auth.currentUser?.id);
  late final CanSeeEquityCounter _canSeeEquityCounter = makeCanSeeEquityCounter(
      repository: _repository, currentUserId: () => client.auth.currentUser?.id);

  /// « Ajouter une tâche », pour les features qui ajoutent au planning sans
  /// passer par l'écran des tâches (la dictée, FAM-10).
  CreateTask get createTask => _createTask;

  /// L'onglet Accueil de l'app Famille : la semaine de la personne aidée.
  Widget weekPage({required String careRecipientId}) => WeekPage(
        careRecipientId: careRecipientId,
        listWeekTasks: _listWeekTasks,
        takeTask: _takeTask,
        currentUserId: () => client.auth.currentUser?.id,
        createTask: _createTask,
        completeTask: _completeTask,
      );

  Widget page({required String? careRecipientId}) => TasksPage(
        careRecipientId: careRecipientId,
        listTasks: _listTasks,
        listTasksOfType: _listTasksOfType,
        currentUserId: () => client.auth.currentUser?.id,
        takeTask: _takeTask,
        completeTask: _completeTask,
        listPayers: _listPayers,
        createTask: _createTask,
        getEquityCounter: _getEquityCounter,
        canSeeEquityCounter: _canSeeEquityCounter,
      );

  /// L'onglet Équité de l'app Famille, ouvert à tout le cercle.
  Widget equityPage({required String careRecipientId}) => EquityPage(
        careRecipientId: careRecipientId,
        getEquityCounter: _getEquityCounter,
        currentUserId: () => client.auth.currentUser?.id,
      );
}
