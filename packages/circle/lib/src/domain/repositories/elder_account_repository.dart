import 'package:vca_shared/vca_shared.dart';

/// Contrat de création du compte Aîné. Créer un compte pour quelqu'un d'autre demande
/// la clé secrète : la data passe par une fonction serveur.
abstract interface class ElderAccountRepository {
  /// Crée le compte Aîné de la personne aidée et retourne l'identifiant du compte.
  /// [email] et [password] sont déjà validés par le use case.
  Future<Result<String>> createElderAccount(
      {required String careRecipientId, required String email, required String password});
}
