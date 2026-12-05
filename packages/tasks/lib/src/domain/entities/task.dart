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

/// Ce que le planning montre du statut d'une tâche, d'un coup d'oeil.
///
/// Le domain dit seulement de quel cas il s'agit : la couleur et le libellé
/// sont choisis par la presentation.
enum TaskStatusIndication {
  /// `a_faire` sans responsable : personne ne s'en occupe, c'est l'urgence.
  nobody,

  /// `a_faire` avec un responsable : quelqu'un s'est proposé, sans plus.
  toDo,

  /// `en_attente`, avec ou sans responsable.
  waiting,

  /// `pris_en_charge`. Le statut fait foi, même si le responsable a été effacé.
  takenCare,

  /// `fait` : la tâche est terminée.
  done,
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
    this.assignedTo,
    this.assigneeName,
    this.note = '',
    this.paidBy,
    this.payerName,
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

  /// Profil du responsable (`tasks.assigned_to`). Null quand personne ne s'en occupe.
  final String? assignedTo;

  /// Pseudo du responsable. Null quand la base ne le laisse pas lire :
  /// l'écran ne montre alors jamais l'identifiant à la place.
  final String? assigneeName;

  /// Note libre de la tâche. Vide quand il n'y en a pas, comme dans la base.
  final String note;

  /// Profil du payeur d'une dépense (`tasks.paid_by`), choisi quand elle est
  /// marquée faite. Null tant que personne n'est désigné.
  final String? paidBy;

  /// Pseudo du payeur. Null quand la base ne le laisse pas lire.
  final String? payerName;

  /// Le cas à montrer dans le planning. Seule une tâche `a_faire` dépend du
  /// responsable : les autres statuts parlent d'eux-mêmes.
  TaskStatusIndication get statusIndication => switch (status) {
        TaskStatus.aFaire =>
          assignedTo == null ? TaskStatusIndication.nobody : TaskStatusIndication.toDo,
        TaskStatus.enAttente => TaskStatusIndication.waiting,
        TaskStatus.prisEnCharge => TaskStatusIndication.takenCare,
        TaskStatus.fait => TaskStatusIndication.done,
      };
}
