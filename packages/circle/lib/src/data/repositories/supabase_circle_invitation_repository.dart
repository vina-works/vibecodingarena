import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/circle_invitation.dart';
import '../../domain/repositories/circle_invitation_repository.dart';

class SupabaseCircleInvitationRepository implements CircleInvitationRepository {
  SupabaseCircleInvitationRepository(this._client);

  final SupabaseClient _client;

  /// La fonction rend une table d'une seule ligne : le jeton en clair n'existe que là.
  @override
  Future<Result<CreatedCircleInvitation>> createInvitation({required String careRecipientId, required String email}) =>
      _guard(_createError, () async {
        final rows =
            await _client.rpc(
                  'create_circle_invitation',
                  params: {'p_care_recipient_id': careRecipientId, 'p_email': email},
                )
                as List;
        return createdCircleInvitationFromRow(rows.single as Map<String, dynamic>);
      });

  @override
  Future<Result<List<CircleInvitation>>> listOpenInvitations({required String careRecipientId}) =>
      _guard(_listError, () async {
        final rows = await _client
            .from('circle_invitations')
            .select(_columns)
            .eq('care_recipient_id', careRecipientId)
            .isFilter('accepted_at', null)
            .isFilter('revoked_at', null);
        return [for (final row in rows) circleInvitationFromRow(row)];
      });

  @override
  Future<Result<void>> revokeInvitation({required String invitationId}) => _guard(_revokeError, () async {
    await _client.rpc('revoke_circle_invitation', params: {'p_invitation_id': invitationId});
  });

  Future<Result<T>> _guard<T>(AppError fallback, Future<T> Function() run) async {
    if (_client.auth.currentUser == null) return const Result.err(_signedOut);
    try {
      return Result.ok(await run());
    } on PostgrestException catch (e) {
      return Result.err(invitationErrorFromCode(e.code, fallback));
    } catch (_) {
      return Result.err(fallback);
    }
  }
}

/// Les colonnes lisibles de `circle_invitations`. Jamais `*` : `token_hash` n'est
/// accordé à personne, et le demander ferait échouer toute la lecture.
const _columns = 'id, care_recipient_id, email, invited_by, created_at, expires_at, accepted_at, revoked_at';

const _signedOut = AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.');
const _createError = AppError(AppErrorCode.unexpected, "L'invitation n'a pas pu être créée. Réessaie.");
const _listError = AppError(AppErrorCode.unexpected, "Les invitations n'ont pas pu se charger. Réessaie.");
const _revokeError = AppError(AppErrorCode.unexpected, "L'invitation n'a pas pu être annulée. Réessaie.");

/// Traduit le code Postgres levé par les fonctions d'invitation en [AppError].
/// Un code hors du contrat rend [fallback].
AppError invitationErrorFromCode(String? code, AppError fallback) => switch (code) {
  '42501' => const AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça."),
  '54000' => const AppError(AppErrorCode.conflict, "Trop d'invitations en attente. Réessaie plus tard."),
  '22023' => const AppError(AppErrorCode.validation, "Cette adresse e-mail n'est pas valide."),
  'P0002' => const AppError(AppErrorCode.notFound, "Cette invitation n'existe plus."),
  '55000' => const AppError(AppErrorCode.conflict, 'Cette invitation a déjà été acceptée.'),
  _ => fallback,
};

/// Transforme une ligne de `public.circle_invitations` en [CircleInvitation].
CircleInvitation circleInvitationFromRow(Map<String, dynamic> row) => CircleInvitation(
  id: row['id'] as String,
  careRecipientId: row['care_recipient_id'] as String,
  email: row['email'] as String,
  invitedBy: row['invited_by'] as String,
  createdAt: DateTime.parse(row['created_at'] as String),
  expiresAt: DateTime.parse(row['expires_at'] as String),
  acceptedAt: _date(row['accepted_at']),
  revokedAt: _date(row['revoked_at']),
);

/// Transforme la ligne rendue par `create_circle_invitation` en [CreatedCircleInvitation].
CreatedCircleInvitation createdCircleInvitationFromRow(Map<String, dynamic> row) => CreatedCircleInvitation(
  id: row['id'] as String,
  token: row['token'] as String,
  expiresAt: DateTime.parse(row['expires_at'] as String),
);

DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);
