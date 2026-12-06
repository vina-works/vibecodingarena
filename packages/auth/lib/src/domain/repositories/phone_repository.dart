import 'package:vca_shared/vca_shared.dart';

/// Le téléphone du compte connecté. Un contrat à part d'[AuthRepository] :
/// les faux backends des scénarios d'acceptation n'ont pas à le connaître.
abstract interface class PhoneRepository {
  /// Le numéro enregistré sur son propre profil, ou `null`.
  Future<Result<String?>> myPhone();

  /// Enregistre [phone] sur son propre profil, ou l'efface si `null`.
  /// [phone] est déjà validé et nettoyé par le use case.
  Future<Result<void>> updateMyPhone(String? phone);
}
