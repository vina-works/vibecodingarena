import '../domain/entities/task.dart';

/// Libellé du type de tâche, tel qu'il s'affiche dans le planning.
String taskTypeLabel(TaskType type) => switch (type) {
      TaskType.rdv => 'Rendez-vous',
      TaskType.course => 'Course',
      TaskType.depense => 'Dépense',
      TaskType.accompagnement => 'Accompagnement',
    };

const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// Échéance en heure locale, par exemple « le 9 décembre 2026 à 14 h 30 ».
/// Écrite à la main pour ne pas ajouter de dépendance au package.
String dueAtLabel(DateTime? dueAt) {
  if (dueAt == null) return 'sans échéance';
  final local = dueAt.toLocal();
  final minutes = local.minute.toString().padLeft(2, '0');
  return 'le ${local.day} ${_months[local.month - 1]} ${local.year} à ${local.hour} h $minutes';
}
