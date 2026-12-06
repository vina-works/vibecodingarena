import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/phone_repository.dart';

/// `phone` n'est pas lisible en direct (voir la migration du schéma) : on le lit
/// par `my_phone()`, et on l'écrit sur sa propre ligne de `profiles`.
class SupabasePhoneRepository implements PhoneRepository {
  SupabasePhoneRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<String?>> myPhone() =>
      _guard(_loadError, (_) async => phoneFromRpc(await _client.rpc('my_phone')));

  @override
  Future<Result<void>> updateMyPhone(String? phone) => _guard(_saveError, (uid) async {
        // Sans ligne rendue, rien n'a été écrit (RLS ou profil absent) : pas un succès.
        final rows = await _client.from('profiles').update({'phone': phone}).eq('id', uid).select('id');
        if (rows.isEmpty) throw StateError('Aucune ligne de profiles mise à jour.');
      });

  Future<Result<T>> _guard<T>(AppError fallback, Future<T> Function(String uid) run) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const Result.err(_signedOut);
    try {
      return Result.ok(await run(uid));
    } on AuthException {
      return const Result.err(_signedOut);
    } on PostgrestException catch (e) {
      return Result.err(_expiredSessionCodes.contains(e.code) ? _signedOut : fallback);
    } catch (_) {
      return Result.err(fallback);
    }
  }
}

/// Codes d'un jeton refusé : le statut HTTP 401, ou ceux de PostgREST (JWT absent,
/// invalide ou expiré).
const _expiredSessionCodes = {'401', 'PGRST301', 'PGRST302', 'PGRST303'};

/// Lit la réponse de `my_phone()` : le numéro, ou `null` s'il est absent ou vide.
/// Une autre forme lève une erreur, que `_guard` change en message.
String? phoneFromRpc(Object? value) => switch (value) {
      null => null,
      final String phone when phone.trim().isEmpty => null,
      final String phone => phone.trim(),
      _ => throw FormatException('Réponse inattendue de my_phone : $value'),
    };

const _signedOut = AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.');
const _loadError = AppError(AppErrorCode.unexpected, "Ton numéro n'a pas pu se charger. Réessaie.");
const _saveError = AppError(AppErrorCode.unexpected, "Ton numéro n'a pas pu être enregistré. Réessaie.");
