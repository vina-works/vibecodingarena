import 'payer.dart';
import 'task.dart';

/// La période d'un compteur d'équité : un mois ou une année civile, à l'heure
/// locale. [start] est compris, [end] ne l'est pas.
class EquityPeriod {
  const EquityPeriod._(this.year, this.month);

  /// Le mois de [day].
  factory EquityPeriod.month(DateTime day) => EquityPeriod._(day.year, day.month);

  /// L'année civile de [day].
  factory EquityPeriod.year(DateTime day) => EquityPeriod._(day.year, null);

  final int year;

  /// Null pour une année entière.
  final int? month;

  bool get isYear => month == null;

  DateTime get start => DateTime(year, month ?? 1);

  /// `DateTime` reporte le mois 13 sur janvier de l'année suivante.
  DateTime get end => month == null ? DateTime(year + 1) : DateTime(year, month! + 1);

  @override
  bool operator ==(Object other) =>
      other is EquityPeriod && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// Une tâche `fait`, avec ce que le compteur d'équité en retient.
class DoneTask {
  const DoneTask({
    required this.type,
    this.amount,
    this.assignedTo,
    this.paidBy,
    this.dueAt,
    this.endsAt,
    this.doneAt,
  });

  final TaskType type;

  /// Montant en euros d'une dépense. Null quand il n'est pas connu.
  final double? amount;

  /// Responsable (`tasks.assigned_to`) : à lui le temps donné.
  final String? assignedTo;

  /// Payeur d'une dépense (`tasks.paid_by`) : à lui l'argent avancé.
  final String? paidBy;

  /// Début (`tasks.due_at`) et fin (`tasks.ends_at`) de la tâche.
  final DateTime? dueAt;
  final DateTime? endsAt;

  /// Le moment où elle est passée en `fait`, posé par la base.
  final DateTime? doneAt;

  /// Le temps donné : de l'échéance à la fin. Null quand l'une des deux manque.
  Duration? get duration => switch ((dueAt, endsAt)) {
    (final start?, final end?) => end.difference(start),
    _ => null,
  };
}

/// La part d'un membre du cercle dans le compteur d'équité : ce qu'il a fait,
/// le temps qu'il a donné, ce qu'il a payé.
class EquityShare {
  const EquityShare({
    required this.profileId,
    this.displayName,
    this.doneTasks = 0,
    this.minutes = 0,
    this.paidCents = 0,
  });

  final String profileId;

  /// Pseudo du membre. Null quand la base ne le laisse pas lire.
  final String? displayName;

  /// Tâches `fait` dont il est le responsable (`assigned_to`), tous types confondus.
  final int doneTasks;

  /// Temps donné, en minutes : la durée des tâches `fait` dont il est le
  /// responsable, quand elle est connue.
  final int minutes;

  /// Somme des dépenses `fait` dont il est le payeur (`paid_by`), en centimes :
  /// additionner des centimes entiers évite les écarts d'arrondi des décimaux.
  final int paidCents;

  /// [paidCents] en euros.
  double get paidAmount => paidCents / 100;

  @override
  bool operator ==(Object other) =>
      other is EquityShare &&
      other.profileId == profileId &&
      other.displayName == displayName &&
      other.doneTasks == doneTasks &&
      other.minutes == minutes &&
      other.paidCents == paidCents;

  @override
  int get hashCode => Object.hash(profileId, displayName, doneTasks, minutes, paidCents);

  @override
  String toString() => 'EquityShare($profileId, $displayName, $doneTasks, $minutes, $paidCents)';
}

/// Qui fait quoi, qui paie quoi dans le cercle d'une personne aidée (voir
/// « Compteur d'équité » dans le glossaire). Calculé, jamais stocké.
class EquityCounter {
  const EquityCounter(
    this.shares, {
    this.withoutDuration = 0,
    this.monthlyMinutes = const [],
    this.monthlyCents = const [],
  });

  /// Une part par membre de [members], même à zéro, dans l'ordre du cercle :
  /// les lignes viennent du cercle, jamais des tâches. Une tâche dont le
  /// responsable ou le payeur n'est plus dans le cercle ne compte pour personne.
  factory EquityCounter.of({required List<Payer> members, required List<DoneTask> tasks}) {
    final ids = {for (final m in members) m.profileId};
    final done = <String, int>{};
    final minutes = <String, int>{};
    final paid = <String, int>{};
    final monthlyMinutes = List.filled(12, 0);
    final monthlyCents = List.filled(12, 0);
    var withoutDuration = 0;
    for (final task in tasks) {
      final month = task.doneAt?.toLocal().month;
      if (task.assignedTo case final assignee? when ids.contains(assignee)) {
        done[assignee] = (done[assignee] ?? 0) + 1;
        final duration = task.duration;
        if (duration == null || duration.isNegative) {
          // Une dépense n'a pas de fin à saisir : elle ne manque de rien.
          if (task.type != TaskType.depense) withoutDuration++;
        } else {
          minutes[assignee] = (minutes[assignee] ?? 0) + duration.inMinutes;
          if (month != null) monthlyMinutes[month - 1] += duration.inMinutes;
        }
      }
      final amount = task.amount;
      if (task.type == TaskType.depense && amount != null) {
        if (task.paidBy case final payer? when ids.contains(payer)) {
          final cents = (amount * 100).round();
          paid[payer] = (paid[payer] ?? 0) + cents;
          if (month != null) monthlyCents[month - 1] += cents;
        }
      }
    }
    final shares = [
      for (final m in members)
        EquityShare(
          profileId: m.profileId,
          displayName: m.displayName,
          doneTasks: done[m.profileId] ?? 0,
          minutes: minutes[m.profileId] ?? 0,
          paidCents: paid[m.profileId] ?? 0,
        ),
    ];
    return EquityCounter(
      List.unmodifiable(shares),
      withoutDuration: withoutDuration,
      monthlyMinutes: List.unmodifiable(monthlyMinutes),
      monthlyCents: List.unmodifiable(monthlyCents),
    );
  }

  final List<EquityShare> shares;

  /// Tâches faites comptées sans durée : leur fin ou leur échéance manque.
  final int withoutDuration;

  /// Temps donné et argent avancé par mois de réalisation (`done_at`), de
  /// janvier à décembre. Vides pour un compteur construit à la main.
  final List<int> monthlyMinutes;
  final List<int> monthlyCents;
}
