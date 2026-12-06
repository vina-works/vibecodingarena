import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/phone_sharing.dart';
import '../../domain/repositories/phone_sharing_repository.dart';

/// Lit et écrit sa propre ligne de `circle_members`. La base refuse de toute façon
/// qu'un autre coche ce choix (trigger `circle_members_guard_phone_shared`).
class SupabasePhoneSharingRepository implements PhoneSharingRepository {
  SupabasePhoneSharingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<PhoneSharing>> myPhoneSharing({required String careRecipientId}) =>
      _guard(_loadError, (uid) async {
        final row = await _client
            .from('circle_members')
            .select('role, joined_at, phone_shared_with_elder')
            .eq('care_recipient_id', careRecipientId)
            .eq('profile_id', uid)
            .maybeSingle();
        return phoneSharingFromRow(row);
      });

  /// `.select` fait rendre les lignes touchées : une mise à jour qui ne touche rien
  /// (ligne absente, RLS) n'est pas prise pour un succès.
  @override
  Future<Result<void>> setPhoneSharedWithElder({required String careRecipientId, required bool shared}) =>
      _guard(_saveError, (uid) async {
        final rows = await _client
            .from('circle_members')
            .update({'phone_shared_with_elder': shared})
            .eq('care_recipient_id', careRecipientId)
            .eq('profile_id', uid)
            .select('profile_id');
        if (rows.isEmpty) throw StateError('aucune ligne touchée');
      });

  Future<Result<T>> _guard<T>(AppError fallback, Future<T> Function(String uid) run) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const Result.err(_signedOut);
    try {
      return Result.ok(await run(uid));
    } catch (_) {
      return Result.err(fallback);
    }
  }
}

/// Transforme sa ligne de `circle_members` en [PhoneSharing]. Seul un aidant
/// principal entré dans le cercle est appelé par le bouton SOS, comme dans
/// `my_sos_contact()`. Sans ligne : hors du cercle.
PhoneSharing phoneSharingFromRow(Map<String, dynamic>? row) => PhoneSharing(
      isPrincipal: row != null && row['role'] == 'principal' && row['joined_at'] != null,
      shared: row?['phone_shared_with_elder'] == true,
    );

const _signedOut = AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.');
const _loadError = AppError(AppErrorCode.unexpected, "Ton choix pour le bouton SOS n'a pas pu se charger. Réessaie.");
const _saveError = AppError(AppErrorCode.unexpected, "Ton choix n'a pas pu être enregistré. Réessaie.");
