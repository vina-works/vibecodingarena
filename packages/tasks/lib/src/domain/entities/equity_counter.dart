import 'payer.dart';
import 'task.dart';

/// La part d'un membre du cercle dans le compteur d'équité : ce qu'il a fait,
/// ce qu'il a payé.
class EquityShare {
  const EquityShare({
    required this.profileId,
    this.displayName,
    this.doneTasks = 0,
    this.paidCents = 0,
  });

  final String profileId;

  /// Pseudo du membre. Null quand la base ne le laisse pas lire.
  final String? displayName;

  /// Tâches `fait` dont il est le responsable (`assigned_to`), tous types confondus.
  final int doneTasks;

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
      other.paidCents == paidCents;

  @override
  int get hashCode => Object.hash(profileId, displayName, doneTasks, paidCents);

  @override
  String toString() => 'EquityShare($profileId, $displayName, $doneTasks, $paidCents)';
}

/// Qui fait quoi, qui paie quoi dans le cercle d'une personne aidée (voir
/// « Compteur d'équité » dans le glossaire). Calculé, jamais stocké.
class EquityCounter {
  const EquityCounter(this.shares);

  /// Une part par membre de [members], même à zéro : les lignes viennent du
  /// cercle, jamais des tâches. Une tâche dont le responsable ou le payeur
  /// n'est plus dans le cercle ne compte pour personne.
  factory EquityCounter.of({required List<Payer> members, required List<Task> tasks}) {
    final done = <String, int>{};
    final paid = <String, int>{};
    for (final task in tasks) {
      if (task.status != TaskStatus.fait) continue;
      if (task.assignedTo case final assignee?) done[assignee] = (done[assignee] ?? 0) + 1;
      final amount = task.amount;
      if (task.type == TaskType.depense && amount != null) {
        if (task.paidBy case final payer?) {
          paid[payer] = (paid[payer] ?? 0) + (amount * 100).round();
        }
      }
    }
    final shares = [
      for (final m in members)
        EquityShare(
          profileId: m.profileId,
          displayName: m.displayName,
          doneTasks: done[m.profileId] ?? 0,
          paidCents: paid[m.profileId] ?? 0,
        ),
    ]..sort(_byName);
    return EquityCounter(List.unmodifiable(shares));
  }

  final List<EquityShare> shares;
}

/// Par pseudo, sans tenir compte de la casse ; un pseudo caché passe à la fin.
int _byName(EquityShare a, EquityShare b) {
  final x = a.displayName?.trim().toLowerCase() ?? '';
  final y = b.displayName?.trim().toLowerCase() ?? '';
  if (x.isEmpty != y.isEmpty) return x.isEmpty ? 1 : -1;
  final byName = x.compareTo(y);
  return byName != 0 ? byName : a.profileId.compareTo(b.profileId);
}
