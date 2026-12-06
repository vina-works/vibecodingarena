import 'package:vca_shared/vca_shared.dart';

import '../entities/equity_counter.dart';
import '../entities/payer.dart';
import '../entities/task.dart';
import '../entities/task_week.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class TaskRepository {
  /// Tâches de la personne aidée que l'utilisateur a le droit de voir.
  /// La base filtre (RLS) : un membre d'un autre cercle reçoit une liste vide.
  /// Pour [week], ne lit que les tâches non terminées dans cet intervalle.
  Future<Result<List<Task>>> listTasks({
    required String careRecipientId,
    TaskWeekRange? week,
  });

  /// Pose [assigneeId] comme responsable et passe la tâche en `pris_en_charge`,
  /// seulement si personne ne l'a prise entre-temps et qu'elle n'est pas faite.
  /// Retourne la tâche enregistrée.
  Future<Result<Task>> takeTask({required String taskId, required String assigneeId});

  /// Passe la tâche en `fait`, si elle ne l'est pas déjà. [note] remplace la
  /// note de la tâche ; `null` la laisse telle quelle. [paidBy] pose le payeur
  /// d'une dépense ; `null` n'y touche pas. La base refuse un payeur hors du
  /// cercle. [assigneeId] pose le responsable dans la même écriture, seulement
  /// si la tâche n'en a toujours pas : un responsable posé entre-temps est
  /// gardé et la tâche passe quand même en `fait`. `null` n'y touche pas.
  /// Retourne la tâche enregistrée.
  Future<Result<Task>> completeTask(
      {required String taskId, String? note, String? paidBy, String? assigneeId});

  /// Tâches `fait` de la personne aidée, pour le compteur d'équité. Avec
  /// [from] et [to], seulement celles passées en `fait` dans cet intervalle
  /// ([from] compris, [to] non).
  Future<Result<List<DoneTask>>> listDoneTasks(
      {required String careRecipientId, DateTime? from, DateTime? to});

  /// Membres du cercle de la personne aidée qui peuvent être désignés payeur :
  /// ceux qui ont accepté leur invitation, dans l'ordre d'arrivée.
  Future<Result<List<Payer>>> listPayers({required String careRecipientId});

  /// Vrai quand [profileId] est l'aidant principal (rôle `principal`) du cercle
  /// de la personne aidée.
  Future<Result<bool>> isPrincipal({required String careRecipientId, required String profileId});

  /// Ajoute une tâche au planning de la personne aidée, au nom de [createdBy].
  /// La base pose le statut (`a_faire`) et refuse (RLS) un membre d'un autre
  /// cercle. Retourne la tâche enregistrée.
  Future<Result<Task>> createTask({required String careRecipientId, required String title,
      required TaskType type, DateTime? dueAt, required String note, double? amount,
      required String createdBy});
}
