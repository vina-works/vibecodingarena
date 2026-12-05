import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:vca_shared/vca_shared.dart';
import '../../domain/entities/profile.dart';
import '../../domain/repositories/auth_repository.dart';
import '../link_error.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, {this.redirectTo});

  final SupabaseClient _client;

  /// Adresse où le lien de l'e-mail de récupération ramène l'utilisateur.
  /// Doit figurer dans la liste des redirections autorisées côté Supabase.
  final String? redirectTo;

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

  @override
  Future<Result<void>> requestPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email, redirectTo: redirectTo);
      return const Result.ok(null);
    } on AuthException catch (e) {
      if (e.code == 'over_email_send_rate_limit' || e.statusCode == '429') {
        return const Result.err(
          AppError(
            AppErrorCode.conflict,
            'Trop de demandes. Patiente quelques minutes avant de réessayer.',
          ),
        );
      }
      // Adresse inconnue ou autre refus : même réponse que le succès,
      // pour ne pas révéler quels comptes existent.
      return const Result.ok(null);
    } catch (_) {
      return const Result.err(
        AppError(AppErrorCode.unexpected, 'Une erreur est survenue, réessaie.'),
      );
    }
  }

  @override
  Future<Result<void>> updatePassword(String newPassword) {
    return _guard(() async {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    });
  }

  // Les erreurs du flux (lien invalide...) sont traitées par `linkFailed` :
  // ici on les écarte, sinon elles remontent comme erreur non gérée.
  @override
  Stream<void> get passwordRecoveryStarted => _client.auth.onAuthStateChange
      .handleError((Object _) {})
      .where((state) => state.event == AuthChangeEvent.passwordRecovery)
      .map((_) {});

  /// Liens d'e-mail qui échouent à l'ouverture (expirés, déjà utilisés).
  /// Hors du contrat `AuthRepository` : seul `composeAuth` le branche.
  Stream<AppError> get linkFailed => _client.auth.onAuthStateChange.transform(
        StreamTransformer<AuthState, AppError>.fromHandlers(
          handleData: (_, _) {},
          handleError: (error, _, sink) {
            final failure = appErrorFromLinkFailure(error);
            if (failure != null) sink.add(failure);
          },
        ),
      );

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
      'same_password' => const AppError(
          AppErrorCode.validation,
          "Choisis un mot de passe différent de l'ancien.",
        ),
      'session_not_found' || 'session_expired' => const AppError(
          AppErrorCode.unauthenticated,
          'Le lien a expiré. Redemande un e-mail de récupération.',
        ),
      _ => const AppError(
          AppErrorCode.unauthenticated,
          'Connexion impossible, réessaie.',
        ),
    };
  }
}
