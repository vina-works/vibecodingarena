/// Type d'une tâche. Les noms suivent les valeurs de la colonne `tasks.type`.
enum TaskType {
  rdv,
  course,
  depense,
  accompagnement;

  /// Retourne `null` pour une valeur inconnue, pour que la data décide quoi en faire.
  static TaskType? fromName(String? name) {
    for (final type in values) {
      if (type.name == name) return type;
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
  });

  final String id;
  final String careRecipientId;
  final String title;
  final TaskType type;

  /// Échéance de la tâche. Null quand elle n'a pas de date.
  final DateTime? dueAt;
}
