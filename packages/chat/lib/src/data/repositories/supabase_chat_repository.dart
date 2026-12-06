import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/circle_message.dart';
import '../../domain/repositories/chat_repository.dart';

const _columns =
    'id, care_recipient_id, author_id, body, created_at, author:profiles!author_id(display_name, full_name)';

/// Lit une ligne de `circle_messages` avec le nom de son auteur joint depuis `profiles`.
CircleMessage circleMessageFromRow(Map<String, dynamic> row) {
  final author = row['author'];
  final profile = author is Map ? author : const {};
  final name = (profile['display_name'] as String?)?.trim();
  final fullName = (profile['full_name'] as String?)?.trim();
  return CircleMessage(
    id: row['id'] as String,
    careRecipientId: row['care_recipient_id'] as String,
    authorId: row['author_id'] as String,
    authorName: (name != null && name.isNotEmpty) ? name : (fullName ?? ''),
    body: row['body'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
  );
}

class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(this._client);

  final SupabaseClient _client;

  /// La RLS (`circle_messages_select`) ne laisse lire que le fil d'un cercle dont
  /// l'utilisateur est membre : le filtre choisit la personne aidée, il ne protège rien.
  @override
  Future<Result<List<CircleMessage>>> listMessages({required String careRecipientId}) async {
    try {
      final rows = await _client
          .from('circle_messages')
          .select(_columns)
          .eq('care_recipient_id', careRecipientId)
          .order('created_at', ascending: true);
      return Result.ok([for (final row in rows) circleMessageFromRow(row)]);
    } on PostgrestException catch (e) {
      return Result.err(_fromPostgrest(e));
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  @override
  Future<Result<CircleMessage>> sendMessage({
    required String careRecipientId,
    required String body,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return const Result.err(
        AppError(AppErrorCode.unauthenticated, 'Connecte-toi pour écrire dans le fil.'),
      );
    }
    try {
      final row = await _client
          .from('circle_messages')
          .insert({'care_recipient_id': careRecipientId, 'author_id': userId, 'body': body})
          .select(_columns)
          .single();
      return Result.ok(circleMessageFromRow(row));
    } on PostgrestException catch (e) {
      return Result.err(_fromPostgrest(e));
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  AppError _fromPostgrest(PostgrestException e) => e.code == '42501'
      ? const AppError(AppErrorCode.forbidden, 'Le fil est réservé aux membres du cercle.')
      : _unexpected;

  static const _unexpected = AppError(
    AppErrorCode.unexpected,
    'Le fil ne répond pas pour le moment. Réessaie dans un instant.',
  );
}
