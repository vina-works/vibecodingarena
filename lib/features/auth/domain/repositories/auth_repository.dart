import '../../../../shared/result.dart';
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
}
