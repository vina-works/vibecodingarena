import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/equity_counter.dart';
import '../../domain/entities/payer.dart';
import '../../domain/entities/task.dart';
import '../../domain/entities/task_week.dart';
import '../../domain/repositories/task_repository.dart';

class SupabaseTaskRepository implements TaskRepository {
  SupabaseTaskRepository(this._client);

  final SupabaseClient _client;

  /// La RLS (`tasks_select`) ne laisse passer que les tâches d'un cercle dont
  /// l'utilisateur est membre : le filtre ci-dessous choisit la personne aidée,
  /// il ne protège rien.
  @override
  Future<Result<List<Task>>> listTasks({
    required String careRecipientId,
    TaskWeekRange? week,
  }) async {
    try {
      var query = _client.from('tasks').select(_columns).eq('care_recipient_id', careRecipientId);
      if (week != null) {
        // Filtre avant la limite de lignes : les tâches passées ne remplissent pas la réponse.
        query = query
            .gte('due_at', week.start.toUtc().toIso8601String())
            .lt('due_at', week.end.toUtc().toIso8601String())
            .neq('status', TaskStatus.fait.dbName);
      }
      final rows = await query.order('due_at', ascending: true, nullsFirst: false);
      return Result.ok([for (final row in rows) taskFromRow(row)]);
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        return const Result.err(
          AppError(AppErrorCode.forbidden, "Tu n'as pas accès à ce planning."),
        );
      }
      return const Result.err(_unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  /// Même RLS que [listTasks]. Le filtre sur `done_at` se fait en base : une
  /// année de tâches ne remplit pas la limite de lignes de la réponse.
  @override
  Future<Result<List<DoneTask>>> listDoneTasks(
      {required String careRecipientId, DateTime? from, DateTime? to}) async {
    try {
      var query = _client
          .from('tasks')
          .select('type, amount, assigned_to, paid_by, due_at, ends_at, done_at')
          .eq('care_recipient_id', careRecipientId)
          .eq('status', TaskStatus.fait.dbName);
      if (from != null) query = query.gte('done_at', from.toUtc().toIso8601String());
      if (to != null) query = query.lt('done_at', to.toUtc().toIso8601String());
      final rows = await query;
      return Result.ok([for (final row in rows) doneTaskFromRow(row)]);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  /// Les conditions sur `assigned_to` et `status` évitent d'écraser un responsable
  /// posé entre-temps : aucune ligne modifiée veut dire que la tâche n'est plus libre.
  @override
  Future<Result<Task>> takeTask({required String taskId, required String assigneeId}) =>
      _updateFirst(
        taskId,
        [
          (
            values: {'assigned_to': assigneeId, 'status': TaskStatus.prisEnCharge.dbName},
            onlyUnassigned: true,
          ),
        ],
        nothingChanged: "Quelqu'un vient de la prendre.",
      );

  @override
  Future<Result<Task>> completeTask(
          {required String taskId, String? note, String? paidBy, String? assigneeId}) =>
      _updateFirst(
        taskId,
        taskCompletionWrites(note: note, paidBy: paidBy, assigneeId: assigneeId),
        nothingChanged: "Cette tâche est déjà faite, ou tu n'y as plus accès.",
      );

  /// `circle_members` appartient à la feature circle : on le lit par le nom de
  /// la table (règle 8), pour proposer les mêmes payeurs que ceux que la base
  /// accepte (trigger `tasks_guard_paid_by`). La RLS `circle_members_select`
  /// réserve la liste aux membres du cercle ; celle de `profiles` peut cacher
  /// un pseudo, PostgREST rend alors `profiles: null`. Le trigger accepte aussi
  /// le créateur de la personne aidée sans ligne dans `circle_members` ; la
  /// création du cercle l'y inscrit `principal`, il est donc listé en pratique.
  @override
  Future<Result<List<Payer>>> listPayers({required String careRecipientId}) async {
    try {
      final rows = await _client
          .from('circle_members')
          .select('profile_id, profiles(display_name)')
          .eq('care_recipient_id', careRecipientId)
          .not('joined_at', 'is', null)
          // L'ordre d'arrivée donne sa couleur à chacun dans les jauges d'équité.
          .order('joined_at', ascending: true)
          .order('profile_id', ascending: true);
      return Result.ok([for (final row in rows) payerFromRow(row)]);
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbiddenPayers : _payersFailed);
    } catch (_) {
      return const Result.err(_payersFailed);
    }
  }

  /// Même logique que le bouton « Créer son compte Aîné » de la feature circle,
  /// lue ici par le nom de la table (règle 8). La RLS `circle_members_select`
  /// laisse toujours lire sa propre ligne : une liste vide veut dire « pas principal ».
  /// Une invitation pas encore acceptée (`joined_at` vide) ne compte pas, comme
  /// dans les triggers `circle_members_guard_role` et `tasks_guard_paid_by`.
  @override
  Future<Result<bool>> isPrincipal(
      {required String careRecipientId, required String profileId}) async {
    try {
      final rows = await _client
          .from('circle_members')
          .select('profile_id')
          .eq('care_recipient_id', careRecipientId)
          .eq('profile_id', profileId)
          .eq('role', 'principal')
          .not('joined_at', 'is', null)
          .limit(1);
      return Result.ok(rows.isNotEmpty);
    } catch (_) {
      return const Result.err(_roleCheckFailed);
    }
  }

  /// La RLS (`tasks_insert`) refuse un membre d'un autre cercle et un
  /// `created_by` qui n'est pas l'utilisateur connecté.
  @override
  Future<Result<Task>> createTask({required String careRecipientId, required String title,
      required TaskType type, DateTime? dueAt, required String note, double? amount,
      required String createdBy}) async {
    try {
      final row = await _client
          .from('tasks')
          .insert(taskInsertRow(careRecipientId: careRecipientId, title: title, type: type,
              dueAt: dueAt, note: note, amount: amount, createdBy: createdBy))
          .select(_columns)
          .single();
      return Result.ok(taskFromRow(row));
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbiddenCreate : _updateFailed);
    } catch (_) {
      return const Result.err(_updateFailed);
    }
  }

  /// N'écrit que `assigned_to`, `status`, `note` et `paid_by`, des colonnes que la
  /// base laisse modifier à un membre du cercle. La RLS `tasks_update` cache les
  /// autres tâches. Deux refus portent le code `23514` : le trigger
  /// `tasks_guard_paid_by` (payeur hors du cercle) et la contrainte
  /// `tasks_paid_by_expense_only` (payeur sur une tâche qui n'est plus une dépense).
  ///
  /// Essaie [writes] dans l'ordre et s'arrête à la première qui modifie la
  /// tâche ; aucune ne la modifie : [nothingChanged].
  Future<Result<Task>> _updateFirst(
    String taskId,
    List<TaskWrite> writes, {
    required String nothingChanged,
  }) async {
    try {
      for (final write in writes) {
        var query = _client
            .from('tasks')
            .update(write.values)
            .eq('id', taskId)
            .neq('status', TaskStatus.fait.dbName);
        if (write.onlyUnassigned) query = query.isFilter('assigned_to', null);
        final rows = await query.select(_columns);
        if (rows.isNotEmpty) return Result.ok(taskFromRow(rows.first));
      }
      return Result.err(AppError(AppErrorCode.conflict, nothingChanged));
    } on PostgrestException catch (e) {
      return Result.err(switch (e.code) {
        '42501' => _forbiddenUpdate,
        '23514' => _checkViolation(e.message),
        _ => _updateFailed,
      });
    } catch (_) {
      return const Result.err(_updateFailed);
    }
  }
}

const _columns = 'id, care_recipient_id, title, type, due_at, status, amount, assigned_to, note, '
    'paid_by, assignee:profiles!assigned_to(display_name), payer:profiles!paid_by(display_name)';

/// Le code `23514` ne dit pas quelle règle a refusé : seul le message le dit.
/// Postgres nomme la contrainte dans le sien ; le trigger du payeur pose le
/// texte de son `raise exception`. Un autre refus n'est attribué à aucun des deux.
AppError _checkViolation(String message) {
  if (message.contains('tasks_paid_by_expense_only')) return _paidByNotExpense;
  if (message.contains('payer must be a member of the circle')) return _payerOutsideCircle;
  return _updateFailed;
}

const _payerOutsideCircle = AppError(AppErrorCode.validation,
    "Cette personne ne fait plus partie du cercle. Choisis quelqu'un d'autre.");

/// Le type de la tâche a changé depuis l'ouverture du détail : un autre membre
/// en a fait autre chose qu'une dépense.
const _paidByNotExpense = AppError(AppErrorCode.conflict,
    "Cette tâche n'est plus une dépense : elle ne peut pas avoir de payeur.");

const _payersFailed =
    AppError(AppErrorCode.unexpected, "Les membres du cercle n'ont pas pu se charger.");

const _roleCheckFailed =
    AppError(AppErrorCode.unexpected, "Ton rôle dans le cercle n'a pas pu se vérifier. Réessaie.");

const _forbiddenPayers =
    AppError(AppErrorCode.forbidden, "Tu n'as pas accès aux membres de ce cercle.");

const _updateFailed =
    AppError(AppErrorCode.unexpected, "La tâche n'a pas pu être enregistrée. Réessaie.");

const _forbiddenUpdate =
    AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de modifier cette tâche.");

const _forbiddenCreate =
    AppError(AppErrorCode.forbidden, "Tu n'as pas le droit d'ajouter une tâche pour ce proche.");

/// Une mise à jour de `public.tasks` : les colonnes écrites, et si elle ne
/// vaut que pour une tâche encore sans responsable (`assigned_to is null`).
typedef TaskWrite = ({Map<String, Object> values, bool onlyUnassigned});

/// Les écritures de « Fait », dans l'ordre où les essayer. Avec [assigneeId],
/// la première pose aussi le responsable, seulement si la tâche n'en a pas ;
/// si quelqu'un l'a prise entre-temps, elle ne modifie rien et la seconde
/// passe la tâche en `fait` en gardant ce responsable.
List<TaskWrite> taskCompletionWrites({String? note, String? paidBy, String? assigneeId}) {
  final values = {'status': TaskStatus.fait.dbName, 'note': ?note, 'paid_by': ?paidBy};
  return [
    if (assigneeId != null) (values: {...values, 'assigned_to': assigneeId}, onlyUnassigned: true),
    (values: values, onlyUnassigned: false),
  ];
}

/// La ligne à insérer dans `public.tasks`. Ni `status`, ni `assigned_to`, ni
/// `source` : la base pose leurs valeurs par défaut (`a_faire`, personne, `manuel`).
Map<String, Object> taskInsertRow({required String careRecipientId, required String title,
        required TaskType type, DateTime? dueAt, required String note, double? amount,
        required String createdBy}) =>
    {
      'care_recipient_id': careRecipientId,
      'title': title,
      'type': type.name,
      'due_at': ?dueAt?.toUtc().toIso8601String(),
      'note': note,
      'amount': ?amount,
      'created_by': createdBy,
    };

const _unexpected = AppError(
  AppErrorCode.unexpected,
  "Le planning n'a pas pu se charger. Réessaie.",
);

/// Transforme une ligne de `public.tasks` en [Task]. Lève une [FormatException]
/// sur une ligne illisible : [SupabaseTaskRepository.listTasks] la change en erreur.
Task taskFromRow(Map<String, dynamic> row) {
  final type = TaskType.fromName(row['type'] as String?);
  if (type == null) {
    throw FormatException('Type de tâche inconnu : ${row['type']}');
  }
  final status = TaskStatus.fromDbName(row['status'] as String?);
  if (status == null) {
    throw FormatException('Statut de tâche inconnu : ${row['status']}');
  }
  final dueAt = row['due_at'] as String?;
  return Task(
    id: row['id'] as String,
    careRecipientId: row['care_recipient_id'] as String,
    title: row['title'] as String,
    type: type,
    dueAt: dueAt == null ? null : DateTime.parse(dueAt),
    status: status,
    amount: _amountFromRow(row['amount']),
    assignedTo: row['assigned_to'] as String?,
    assigneeName: _displayNameFromRow(row['assignee']),
    note: row['note'] as String? ?? '',
    paidBy: row['paid_by'] as String?,
    payerName: _displayNameFromRow(row['payer']),
  );
}

/// Transforme une ligne de `public.tasks` en [DoneTask]. Lève une
/// [FormatException] sur un type inconnu ou un montant illisible.
DoneTask doneTaskFromRow(Map<String, dynamic> row) {
  final type = TaskType.fromName(row['type'] as String?) ??
      (throw FormatException('Type de tâche inconnu : ${row['type']}'));
  DateTime? date(String key) => switch (row[key]) {
        final String s => DateTime.parse(s),
        _ => null,
      };
  return DoneTask(
    type: type,
    amount: _amountFromRow(row['amount']),
    assignedTo: row['assigned_to'] as String?,
    paidBy: row['paid_by'] as String?,
    dueAt: date('due_at'),
    endsAt: date('ends_at'),
    doneAt: date('done_at'),
  );
}

/// Transforme une ligne de `public.circle_members` (avec son profil) en [Payer].
Payer payerFromRow(Map<String, dynamic> row) => Payer(
      profileId: row['profile_id'] as String,
      displayName: _displayNameFromRow(row['profiles']),
    );

/// Le pseudo vient d'un profil lié (`assigned_to`, `paid_by`, `profile_id`). La
/// RLS de `profiles` peut cacher ce profil : PostgREST rend alors `null`, et le
/// pseudo reste inconnu.
String? _displayNameFromRow(Object? value) => switch (value) {
      final Map<String, dynamic> profile => profile['display_name'] as String?,
      _ => null,
    };

/// `tasks.amount` est un `numeric` : PostgREST le rend en nombre JSON, parfois
/// en texte. Postgres accepte aussi `NaN`, qu'on traite comme un montant inconnu.
double? _amountFromRow(Object? value) {
  final amount = switch (value) {
    null => null,
    final num n => n.toDouble(),
    final String s => double.tryParse(s) ??
        (throw FormatException('Montant illisible : $s')),
    _ => throw FormatException('Montant illisible : $value'),
  };
  return amount != null && amount.isFinite ? amount : null;
}
