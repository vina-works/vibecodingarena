/// Type d'une tâche. Les noms suivent les valeurs de la colonne `tasks.type`.
enum TaskType {
  rdv,
  course,
  depense,
  accompagnement;

  /// Retourne `null` pour une valeur inconnue, pour que la data décide quoi en faire.
  static TaskType? fromName(String? name) => values.asNameMap()[name];
}

/// Statut d'une tâche. [dbName] suit les valeurs de la colonne `tasks.status`.
enum TaskStatus {
  aFaire('a_faire'),
  enAttente('en_attente'),
  prisEnCharge('pris_en_charge'),
  fait('fait');

  const TaskStatus(this.dbName);

  final String dbName;

  /// Retourne `null` pour une valeur inconnue, pour que la data décide quoi en faire.
  static TaskStatus? fromDbName(String? name) {
    for (final status in values) {
      if (status.dbName == name) return status;
    }
    return null;
  }
}

/// Une action du planning partagé d'une personne aidée (voir « Tâche » dans le glossaire).
class Task {
  const Task({
    required this.id,
    required this.careRecipientId,
    required this.title,
    required this.type,
    required this.dueAt,
    this.status = TaskStatus.aFaire,
    this.amount,
  });

  final String id;
  final String careRecipientId;
  final String title;
  final TaskType type;

  /// Échéance de la tâche. Null quand elle n'a pas de date.
  final DateTime? dueAt;

  /// `a_faire` par défaut, comme dans la base.
  final TaskStatus status;

  /// Montant en euros d'une dépense. Null quand il n'est pas encore connu.
  final double? amount;
}
