import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';
import '../entities/circle_member.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class CareRecipientRepository {
  /// Les personnes aidées dont l'utilisateur fait partie du cercle familial.
  Future<Result<List<CareRecipient>>> listMyCareRecipients();

  /// La personne aidée dont le compte connecté est le compte Aîné lié
  /// (`care_recipients.account_id`), ou `null` si aucune fiche n'y est liée.
  Future<Result<CareRecipient?>> linkedCareRecipient();

  /// Crée la personne aidée et inscrit l'utilisateur comme membre `principal`
  /// de son cercle. [fullName], [city] et [interests] sont déjà validés par le use case.
  Future<Result<CareRecipient>> createCareRecipient(
      {required String fullName, String? city, List<String> interests = const []});

  /// Change la ville de la personne aidée [careRecipientId], ou l'efface si [city]
  /// est `null`. [city] est déjà validée par le use case. Retourne la fiche à jour.
  Future<Result<CareRecipient>> updateCareRecipientCity({required String careRecipientId, required String? city});

  /// Remplace les centres d'intérêt de la personne aidée [careRecipientId]. Une liste
  /// vide les efface. [interests] est déjà validée par le use case. Retourne la fiche à jour.
  Future<Result<CareRecipient>> updateCareRecipientInterests(
      {required String careRecipientId, required List<String> interests});

  /// Les membres du cercle familial de la personne aidée [careRecipientId], dans n'importe quel ordre.
  Future<Result<List<CircleMember>>> listCircleMembers({required String careRecipientId});

  /// Enregistre le choix de partage du compte connecté pour ce cercle.
  /// La base refuse de modifier la ligne d'un autre membre (trigger, 42501).
  Future<Result<CircleMember>> setPhoneShared({required String careRecipientId, required bool shared});
}
