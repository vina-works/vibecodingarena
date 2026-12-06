import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/repositories/phone_repository.dart';

const _unauthenticatedError = AppError(
  AppErrorCode.unauthenticated,
  'Ta session a expiré. Reconnecte-toi.',
);

const _loadError = AppError(
  AppErrorCode.unexpected,
  "Ton numéro n'a pas pu se charger. Réessaie.",
);

const _forbiddenError = AppError(
  AppErrorCode.forbidden,
  "Tu n'as pas le droit de faire ça.",
);

const _saveError = AppError(
  AppErrorCode.unexpected,
  "Ton numéro n'a pas pu être enregistré. Réessaie.",
);

class SupabasePhoneRepository implements PhoneRepository {
  SupabasePhoneRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<String?>> myPhone() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      return const Result.err(_unauthenticatedError);
    }
    try {
      final res = await _client.rpc('my_phone');
      final raw = res as String?;
      final trimmed = raw?.trim();
      final phone = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
      return Result.ok(phone);
    } catch (_) {
      return const Result.err(_loadError);
    }
  }

  @override
  Future<Result<void>> savePhone(String? phone) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      return const Result.err(_unauthenticatedError);
    }
    try {
      await _client.from('profiles').update({'phone': phone}).eq('id', uid);
      return const Result.ok(null);
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        return const Result.err(_forbiddenError);
      }
      return const Result.err(_saveError);
    } catch (_) {
      return const Result.err(_saveError);
    }
  }
}
