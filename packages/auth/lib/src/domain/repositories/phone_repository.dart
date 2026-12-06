import 'package:vca_shared/vca_shared.dart';

abstract interface class PhoneRepository {
  /// Le téléphone du profil connecté, ou null s'il n'y en a pas.
  Future<Result<String?>> myPhone();

  /// Enregistre [phone] (déjà normalisé) sur le profil connecté, ou l'efface si null.
  Future<Result<void>> savePhone(String? phone);
}
