import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/invitation_preview.dart';
import '../../domain/repositories/invitation_acceptance_repository.dart';

class SupabaseInvitationAcceptanceRepository implements InvitationAcceptanceRepository {
  SupabaseInvitationAcceptanceRepository(this._client);

  final SupabaseClient _client;

  /// La fonction ne consomme rien : l'aperçu peut s'ouvrir autant de fois qu'il faut.
  @override
  Future<Result<InvitationPreview>> previewInvitation({required String token}) =>
      _guard(_previewError, () async => invitationPreviewFromRow(await _single('circle_invitation_preview', token)));

  @override
  Future<Result<AcceptInvitationOutcome>> acceptInvitation({required String token}) =>
      _guard(_acceptError, () async => acceptOutcomeFromRow(await _single('accept_circle_invitation', token)));

  /// Les deux fonctions rendent une table d'une seule ligne.
  Future<Map<String, dynamic>> _single(String function, String token) async {
    final rows = await _client.rpc(function, params: {'p_token': token}) as List;
    return rows.single as Map<String, dynamic>;
  }

  /// Les fonctions ne sont ouvertes qu'aux comptes connectés : sans session, inutile d'appeler.
  Future<Result<T>> _guard<T>(AppError fallback, Future<T> Function() run) async {
    if (_client.auth.currentUser == null) return const Result.err(_signedOut);
    try {
      return Result.ok(await run());
    } catch (e) {
      return Result.err(invitationAcceptanceErrorFrom(e, fallback));
    }
  }
}

const _signedOut = AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.');
const _forbidden = AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça.");
const _previewError = AppError(AppErrorCode.unexpected, "L'invitation n'a pas pu se charger. Réessaie.");
const _acceptError = AppError(AppErrorCode.unexpected, "Tu n'as pas pu rejoindre le cercle. Réessaie.");

/// Traduit une erreur levée pendant l'appel en [AppError]. Seul `42501` a un sens à part.
AppError invitationAcceptanceErrorFrom(Object error, AppError fallback) =>
    error is PostgrestException && error.code == '42501' ? _forbidden : fallback;

/// Les statuts que chaque fonction peut rendre, avec leur valeur en base.
const _previewStatuses = {
  'valid': InvitationStatus.valid,
  'expired': InvitationStatus.expired,
  'used': InvitationStatus.used,
  'revoked': InvitationStatus.revoked,
  'already_member': InvitationStatus.alreadyMember,
  'unknown': InvitationStatus.unknown,
};
const _acceptStatuses = {
  'joined': InvitationStatus.joined,
  'already_member': InvitationStatus.alreadyMember,
  'expired': InvitationStatus.expired,
  'used': InvitationStatus.used,
  'revoked': InvitationStatus.revoked,
  'unknown': InvitationStatus.unknown,
};

InvitationStatus _status(Map<String, InvitationStatus> allowed, Object? value) =>
    allowed[value] ?? (throw FormatException("Statut d'invitation inconnu : $value"));

/// Transforme la ligne rendue par `circle_invitation_preview` en [InvitationPreview].
/// Un statut hors de l'aperçu lève une erreur, que `_guard` change en message pour l'utilisateur.
InvitationPreview invitationPreviewFromRow(Map<String, dynamic> row) => InvitationPreview(
  status: _status(_previewStatuses, row['status']),
  careRecipientName: row['care_recipient_name'] as String?,
  inviterName: row['inviter_name'] as String?,
  expiresAt: row['expires_at'] == null ? null : DateTime.parse(row['expires_at'] as String),
);

/// Transforme la ligne rendue par `accept_circle_invitation` en [AcceptInvitationOutcome].
/// Un statut hors de l'acceptation lève une erreur, comme pour l'aperçu.
AcceptInvitationOutcome acceptOutcomeFromRow(Map<String, dynamic> row) => AcceptInvitationOutcome(
  status: _status(_acceptStatuses, row['status']),
  careRecipientId: row['care_recipient_id'] as String?,
);
