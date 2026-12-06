import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/circle_message.dart';
import '../../domain/repositories/circle_message_repository.dart';

const _forbiddenRead = AppError(
  AppErrorCode.forbidden,
  'Tu n\'as pas accès aux messages du cercle de cette personne.',
);
const _forbiddenWrite = AppError(
  AppErrorCode.forbidden,
  'Tu ne peux pas écrire au cercle de cette personne.',
);
const _invalidBody = AppError(
  AppErrorCode.validation,
  'Ton message doit faire entre 1 et $circleMessageMaxLength caractères.',
);
const _unexpectedRead = AppError(
  AppErrorCode.unexpected,
  'Impossible de charger les messages. Réessaie dans un instant.',
);
const _unexpectedWrite = AppError(
  AppErrorCode.unexpected,
  'Ton message n\'est pas parti. Réessaie dans un instant.',
);

/// Lit le fil par `list_circle_messages`, qui rend le nom de chaque auteur et
/// le drapeau `caregivers_only`, et
/// écrit directement dans `circle_messages` : la base pose l'auteur et l'heure.
class SupabaseCircleMessageRepository implements CircleMessageRepository {
  SupabaseCircleMessageRepository(this._client, {String? Function()? currentUserId})
    : _currentUserId = currentUserId ?? (() => _client.auth.currentUser?.id);

  final SupabaseClient _client;
  final String? Function() _currentUserId;

  @override
  Future<Result<List<CircleMessage>>> listMessages({required String careRecipientId}) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'list_circle_messages',
        params: {'p_care_recipient_id': careRecipientId},
      );
      final me = _currentUserId();
      return Result.ok([
        for (final row in rows.cast<Map<String, dynamic>>())
          CircleMessage(
            id: row['id'] as String,
            careRecipientId: row['care_recipient_id'] as String,
            authorId: row['author_id'] as String,
            authorName: circleMessageAuthorName(
              displayName: row['author_display_name'] as String?,
              fullName: row['author_full_name'] as String?,
            ),
            authorPhotoPath: row['author_photo_path'] as String?,
            body: row['body'] as String,
            createdAt: DateTime.parse(row['created_at'] as String),
            isMine: me != null && row['author_id'] == me,
            caregiversOnly: row['caregivers_only'] as bool? ?? false,
          ),
      ]);
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbiddenRead : _unexpectedRead);
    } catch (_) {
      return const Result.err(_unexpectedRead);
    }
  }

  @override
  Future<Result<void>> sendMessage({
    required String careRecipientId,
    required String body,
    bool caregiversOnly = false,
  }) async {
    try {
      await _client.from('circle_messages').insert({
        'care_recipient_id': careRecipientId,
        'body': body,
        // Seulement quand il est vrai : un message pour tout le fil ne dépend
        // pas de la colonne, et le compte Aîné n'y touche jamais.
        if (caregiversOnly) 'caregivers_only': true,
      });
      return const Result.ok(null);
    } on PostgrestException catch (e) {
      return Result.err(switch (e.code) {
        '42501' => _forbiddenWrite,
        '23514' => _invalidBody,
        _ => _unexpectedWrite,
      });
    } catch (_) {
      return const Result.err(_unexpectedWrite);
    }
  }
}
