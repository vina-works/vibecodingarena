import '../domain/entities/equity_counter.dart';
import '../domain/entities/payer.dart';
import '../domain/entities/task.dart';

/// Libellé du type de tâche, tel qu'il s'affiche dans le planning.
String taskTypeLabel(TaskType type) => switch (type) {
      TaskType.rdv => 'Rendez-vous',
      TaskType.course => 'Course',
      TaskType.depense => 'Dépense',
      TaskType.accompagnement => 'Accompagnement',
    };

/// Libellé du statut, en texte seul. Le planning y ajoute la couleur
/// (voir [taskStatusIndicationLabel]).
String taskStatusLabel(TaskStatus status) => switch (status) {
      TaskStatus.aFaire => 'À faire',
      TaskStatus.enAttente => 'En attente',
      TaskStatus.prisEnCharge => 'Pris en charge',
      TaskStatus.fait => 'Fait',
    };

/// Libellé de la pastille du planning. Seul « Personne » est propre à la
/// pastille : les autres reprennent le libellé du statut.
String taskStatusIndicationLabel(TaskStatusIndication indication) => switch (indication) {
      TaskStatusIndication.nobody => 'Personne',
      TaskStatusIndication.toDo => taskStatusLabel(TaskStatus.aFaire),
      TaskStatusIndication.waiting => taskStatusLabel(TaskStatus.enAttente),
      TaskStatusIndication.takenCare => taskStatusLabel(TaskStatus.prisEnCharge),
      TaskStatusIndication.done => taskStatusLabel(TaskStatus.fait),
    };

/// Responsable de [task], vu par le profil connecté [currentUserId].
/// Quand la base ne laisse pas lire le pseudo d'un autre membre, on reste
/// vague plutôt que de montrer un identifiant.
String assigneeLabel(Task task, {required String? currentUserId}) {
  final assignedTo = task.assignedTo;
  if (assignedTo == null) return "Personne pour l'instant";
  if (assignedTo == currentUserId) return 'Toi';
  final name = task.assigneeName?.trim() ?? '';
  return name.isEmpty ? 'Un membre du cercle' : name;
}

/// Le payeur d'une dépense, comme le responsable : « Toi », son pseudo, ou un
/// libellé neutre quand la base cache le profil. Jamais l'identifiant.
String payerLabel(Task task, {required String? currentUserId}) {
  final paidBy = task.paidBy;
  if (paidBy == null) return 'Pas encore désigné';
  if (paidBy == currentUserId) return 'Toi';
  final name = task.payerName?.trim() ?? '';
  return name.isEmpty ? 'Un membre du cercle' : name;
}

/// Un membre proposé comme payeur, avec les mêmes règles que [payerLabel].
String payerChoiceLabel(Payer payer, {required String? currentUserId}) {
  if (payer.profileId == currentUserId) return 'Toi';
  final name = payer.displayName?.trim() ?? '';
  return name.isEmpty ? 'Un membre du cercle' : name;
}

/// Un membre du compteur d'équité, avec les mêmes règles que [payerLabel].
String equityShareLabel(EquityShare share, {required String? currentUserId}) {
  if (share.profileId == currentUserId) return 'Toi';
  final name = share.displayName?.trim() ?? '';
  return name.isEmpty ? 'Un membre du cercle' : name;
}

/// Montant en euros à la française, par exemple « 1 234,50 € », arrondi au centime.
/// Les espaces sont insécables pour que le montant ne se coupe pas en fin de ligne.
String amountLabel(double? amount) {
  if (amount == null || !amount.isFinite) return 'Montant à préciser';
  final cents = (amount * 100).round();
  final sign = cents < 0 ? '-' : '';
  final euros = (cents.abs() ~/ 100)
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => _nbsp);
  final rest = (cents.abs() % 100).toString().padLeft(2, '0');
  return '$sign$euros,$rest$_nbsp€';
}

/// Espace insécable, écrite par son code pour rester visible dans le source.
final _nbsp = String.fromCharCode(0xa0);

const _months = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août',
    'septembre', 'octobre', 'novembre', 'décembre'];

/// Échéance en heure locale, par exemple « le 9 décembre 2026 à 14 h 30 ».
/// Écrite à la main pour ne pas ajouter de dépendance au package.
String dueAtLabel(DateTime? dueAt) {
  if (dueAt == null) return 'sans échéance';
  final local = dueAt.toLocal();
  final minutes = local.minute.toString().padLeft(2, '0');
  return 'le ${local.day} ${_months[local.month - 1]} ${local.year} à ${local.hour} h $minutes';
}
