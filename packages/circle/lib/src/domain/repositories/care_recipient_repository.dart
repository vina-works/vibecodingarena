import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class CareRecipientRepository {
  /// Les personnes aidées dont l'utilisateur fait partie du cercle familial.
  Future<Result<List<CareRecipient>>> listMyCareRecipients();

  /// Crée la personne aidée et inscrit l'utilisateur comme membre `principal`
  /// de son cercle. [fullName] est déjà validé par le use case.
  Future<Result<CareRecipient>> createCareRecipient({required String fullName});
}
