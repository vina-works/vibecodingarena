import 'package:vca_shared/vca_shared.dart';
import '../entities/profile.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class AuthRepository {
  /// Profil de l'utilisateur connecté, ou `null` s'il n'y a pas de session.
  Future<Result<Profile?>> currentProfile();

  Future<Result<Profile>> signIn({required String email, required String password});

  /// Retourne `null` si l'adresse doit d'abord être confirmée par e-mail.
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  });

  Future<Result<void>> signOut();

  /// Envoie l'e-mail de récupération. Retourne `ok` même si l'adresse est
  /// inconnue, pour ne pas révéler quels comptes existent.
  Future<Result<void>> requestPasswordReset(String email);

  /// Change le mot de passe de la session courante (ouverte par le lien de récupération).
  Future<Result<void>> updatePassword(String newPassword);

  /// Émet quand l'utilisateur ouvre un lien de récupération et doit choisir un nouveau mot de passe.
  Stream<void> get passwordRecoveryStarted;
}
