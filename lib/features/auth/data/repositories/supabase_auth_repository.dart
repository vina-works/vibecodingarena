import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../shared/access/app_role.dart';
import '../../../../shared/errors.dart';
import '../../../../shared/result.dart';
import '../../domain/entities/profile.dart';
import '../../domain/repositories/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<Profile?>> currentProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return const Result.ok(null);
    return _guard(() async => _loadProfile(user.id));
  }

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) {
    return _guard(() async {
      final res = await _client.auth
          .signInWithPassword(email: email, password: password);
      final user = res.user;
      if (user == null) {
        throw const AuthException('Identifiants invalides.');
      }
      final profile = await _loadProfile(user.id);
      if (profile == null) {
        throw const AuthException('Profil introuvable.');
      }
      return profile;
    });
  }

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) {
    return _guard(() async {
      final res = await _client.auth.signUp(
        email: email,
        password: password,
        data: displayName == null ? null : {'display_name': displayName},
      );
      // Pas de session : l'adresse doit d'abord être confirmée par e-mail.
      if (res.session == null || res.user == null) return null;
      return _loadProfile(res.user!.id);
    });
  }

  @override
  Future<Result<void>> signOut() => _guard(() => _client.auth.signOut());

  /// La RLS limite la lecture : chacun ne voit que son propre profil.
  Future<Profile?> _loadProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select('id, email, display_name, role')
        .eq('id', userId)
        .maybeSingle();
    if (row == null) return null;
    return Profile(
      id: row['id'] as String,
      email: row['email'] as String,
      displayName: row['display_name'] as String?,
      role: AppRole.fromName(row['role'] as String?),
    );
  }

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on AuthException catch (e) {
      return Result.err(_mapAuth(e));
    } on PostgrestException catch (e) {
      final code = e.code == '42501'
          ? AppErrorCode.forbidden
          : AppErrorCode.unexpected;
      return Result.err(AppError(code, 'Une erreur est survenue, réessaie.'));
    } catch (_) {
      return const Result.err(
        AppError(AppErrorCode.unexpected, 'Une erreur est survenue, réessaie.'),
      );
    }
  }

  AppError _mapAuth(AuthException e) {
    return switch (e.code) {
      'invalid_credentials' => const AppError(
          AppErrorCode.unauthenticated,
          'E-mail ou mot de passe incorrect.',
        ),
      'email_not_confirmed' => const AppError(
          AppErrorCode.unauthenticated,
          'Confirme ton adresse e-mail avant de te connecter.',
        ),
      'user_already_exists' || 'email_exists' => const AppError(
          AppErrorCode.conflict,
          'Un compte existe déjà avec cette adresse.',
        ),
      'weak_password' => const AppError(
          AppErrorCode.validation,
          'Mot de passe trop faible.',
        ),
      _ => const AppError(
          AppErrorCode.unauthenticated,
          'Connexion impossible, réessaie.',
        ),
    };
  }
}
