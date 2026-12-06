/// Type d'une tâche proposée. Mêmes valeurs que `TaskType` de `vca_tasks` et que
/// la colonne `tasks.type` : la feature tasks n'exporte pas son entité, d'où
/// cette copie (voir D-03 dans le glossaire).
enum ProposedTaskType {
  rdv,
  course,
  depense,
  accompagnement;

  /// Retourne `null` pour une valeur inconnue, pour que la data décide quoi en faire.
  static ProposedTaskType? fromName(String? name) => values.asNameMap()[name];
}

/// Une tâche tirée d'une dictée, pas encore enregistrée : l'aidant la vérifie
/// avant tout ajout au planning (FAM-10).
class ProposedTask {
  const ProposedTask({
    required this.title,
    required this.type,
    this.dueAt,
    this.note = '',
    this.amount,
  });

  final String title;
  final ProposedTaskType type;

  /// Échéance de la tâche. Null quand la dictée n'en donne pas.
  final DateTime? dueAt;

  /// Vide quand il n'y en a pas, comme pour une tâche.
  final String note;

  /// Montant en euros, quand l'aidant passe la tâche en type `depense`.
  /// Ignoré pour les autres types.
  final double? amount;
}

/// Une dépense tirée d'une dictée, pas encore enregistrée.
class ProposedExpense {
  const ProposedExpense({required this.title, required this.amount, this.date});

  final String title;

  /// Montant en euros. L'extraction en donne toujours un ; il devient null
  /// quand l'aidant vide le champ, et l'ajout est alors refusé.
  final double? amount;

  /// Jour de la dépense. Null quand la dictée n'en donne pas.
  final DateTime? date;
}

/// Ce que l'extraction tire d'une dictée : des tâches et des dépenses proposées.
class Proposals {
  const Proposals({required this.tasks, required this.expenses});

  final List<ProposedTask> tasks;
  final List<ProposedExpense> expenses;
}

/// Le résultat d'une dictée : le texte transcrit et les propositions tirées.
class Dictation {
  const Dictation({required this.text, required this.proposals});

  final String text;
  final Proposals proposals;
}
