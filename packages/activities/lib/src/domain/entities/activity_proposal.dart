import 'registration_record.dart';

/// Une proposition d'activité faite à la personne aidée (voir « Proposition
/// d'activité » dans le glossaire) : une inscription `proposee` de sa fiche,
/// qu'elle accepte ou refuse depuis l'app Aîné.
class ActivityProposal {
  const ActivityProposal({
    required this.registrationId,
    required this.activityTitle,
    required this.startsAt,
    required this.endsAt,
    required this.location,
    required this.status,
    this.isVisit = false,
  });

  /// L'identifiant de l'inscription (`registrations.id`).
  final String registrationId;
  final String activityTitle;
  final DateTime startsAt;
  final DateTime endsAt;
  final String location;
  final RegistrationStatus status;

  /// Vrai pour une visite (`activities.type = 'visite'`), faux pour une
  /// animation de structure : le texte de la réponse n'est pas le même.
  final bool isVisit;

  /// Encore en attente : la personne aidée peut y répondre.
  bool get isPending => status == RegistrationStatus.proposee;
}
