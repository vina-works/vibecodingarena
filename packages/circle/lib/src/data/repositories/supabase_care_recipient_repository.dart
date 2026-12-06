import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/care_recipient.dart';
import '../../domain/entities/circle_member.dart';
import '../../domain/repositories/care_recipient_repository.dart';

class SupabaseCareRecipientRepository implements CareRecipientRepository {
  SupabaseCareRecipientRepository(this._client);

  final SupabaseClient _client;

  /// La RLS laisse aussi voir à une structure les personnes aidées qu'elle
  /// accueille : on ne garde que celles dont l'utilisateur est dans le cercle,
  /// au sens de `is_in_circle` (créateur ou ligne de `circle_members`).
  @override
  Future<Result<List<CareRecipient>>> listMyCareRecipients() => _guard(_listError, (uid) async {
        final memberships = await _client.from('circle_members').select('care_recipient_id').eq('profile_id', uid);
        final ids = [for (final row in memberships) row['care_recipient_id'] as String];
        final query = _client.from('care_recipients').select(_columns);
        final rows = await (ids.isEmpty
                ? query.eq('created_by', uid)
                : query.or('created_by.eq.$uid,id.in.(${ids.join(',')})'))
            .order('full_name', ascending: true);
        return [for (final row in rows) careRecipientFromRow(row)];
      });

  /// Le filtre sur `account_id` est obligatoire : la RLS laisse aussi lire les
  /// fiches du cercle, et un compte de la famille connecté à l'app Aîné verrait
  /// sinon le nom d'un de ses proches. `account_id` est unique : une ligne au plus.
  @override
  Future<Result<CareRecipient?>> linkedCareRecipient() => _guard(_linkedError, (uid) async {
        final row =
            await _client.from('care_recipients').select('id, full_name').eq('account_id', uid).maybeSingle();
        return row == null ? null : careRecipientFromRow(row);
      });

  /// Deux insertions, dans l'ordre que la RLS impose : la personne aidée d'abord
  /// (`created_by` rend son créateur membre au sens de `is_in_circle`), puis la
  /// ligne `principal` dans `circle_members`, que `circle_members_insert` accepte alors.
  @override
  Future<Result<CareRecipient>> createCareRecipient(
          {required String fullName, String? city, List<String> interests = const []}) =>
      _guard(_createError, (uid) async {
        final row = await _client
            .from('care_recipients')
            .insert(careRecipientInsertRow(fullName: fullName, createdBy: uid, city: city, interests: interests))
            .select(_columns)
            .single();
        final careRecipient = careRecipientFromRow(row);
        try {
          await _client.from('circle_members').insert({
            'care_recipient_id': careRecipient.id,
            'profile_id': uid,
            'role': 'principal',
            'joined_at': DateTime.now().toUtc().toIso8601String(),
          });
        } catch (_) {
          // La personne aidée existe déjà : la redemander créerait un doublon.
          throw const _Partial();
        }
        return careRecipient;
      });

  /// La politique `care_recipients_update` ne refuse pas une fiche hors du cercle :
  /// elle la cache, et l'update ne touche aucune ligne, sans erreur. Sans ligne
  /// rendue, on répond donc « pas le droit », jamais un faux « enregistré ».
  @override
  Future<Result<CareRecipient>> updateCareRecipientCity({required String careRecipientId, required String? city}) =>
      _guard(_updateCityError, (_) async {
        final row = await _client
            .from('care_recipients')
            .update(careRecipientCityUpdate(city))
            .eq('id', careRecipientId)
            .select(_columns)
            .maybeSingle();
        if (row == null) throw const _Hidden();
        return careRecipientFromRow(row);
      });

  /// Même garde que pour la ville : sans ligne rendue, la RLS cache la fiche.
  @override
  Future<Result<CareRecipient>> updateCareRecipientInterests(
          {required String careRecipientId, required List<String> interests}) =>
      _guard(_updateInterestsError, (_) async {
        final row = await _client
            .from('care_recipients')
            .update(careRecipientInterestsUpdate(interests))
            .eq('id', careRecipientId)
            .select(_columns)
            .maybeSingle();
        if (row == null) throw const _Hidden();
        return careRecipientFromRow(row);
      });

  /// Le nom vient de `profiles` par la clé étrangère `profile_id`. Quand la RLS de
  /// `profiles` cache le profil d'un autre membre, PostgREST renvoie `profiles: null` :
  /// le membre reste dans la liste, sans nom.
  @override
  Future<Result<List<CircleMember>>> listCircleMembers({required String careRecipientId}) =>
      _guard(_membersError, (_) async {
        final rows = await _client
            .from('circle_members')
            .select(_circleMemberColumns)
            .eq('care_recipient_id', careRecipientId);
        return [for (final row in rows) circleMemberFromRow(row)];
      });

  @override
  Future<Result<CircleMember>> setPhoneShared({required String careRecipientId, required bool shared}) =>
      _guard(_setPhoneSharedError, (uid) async {
        final row = await _client
            .from('circle_members')
            .update({'phone_shared_with_elder': shared})
            .eq('care_recipient_id', careRecipientId)
            .eq('profile_id', uid)
            .select(_circleMemberColumns)
            .maybeSingle();
        if (row == null) throw const _Hidden();
        return circleMemberFromRow(row);
      });

  Future<Result<T>> _guard<T>(AppError fallback, Future<T> Function(String uid) run) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const Result.err(_signedOut);
    try {
      return Result.ok(await run(uid));
    } on _Partial {
      return const Result.err(_partialError);
    } on _Hidden {
      return const Result.err(_forbidden);
    } on PostgrestException catch (e) {
      if (e.code == '42501') return const Result.err(_forbidden);
      return Result.err(fallback);
    } catch (_) {
      return Result.err(fallback);
    }
  }
}

class _Partial implements Exception {
  const _Partial();
}

/// L'update n'a touché aucune ligne : la RLS cache la fiche à ce compte.
class _Hidden implements Exception {
  const _Hidden();
}

/// Les colonnes de `care_recipients` que lit [careRecipientFromRow].
const _columns = 'id, full_name, city, interests';

const _signedOut = AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.');
const _forbidden = AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça.");
const _listError = AppError(AppErrorCode.unexpected, "Tes proches n'ont pas pu se charger. Réessaie.");
const _linkedError = AppError(AppErrorCode.unexpected, "Ton accueil n'a pas pu se charger. Réessaie.");
const _createError = AppError(AppErrorCode.unexpected, "Ton proche n'a pas pu être créé. Réessaie.");
const _updateCityError =
    AppError(AppErrorCode.unexpected, "La ville de ton proche n'a pas pu être enregistrée. Réessaie.");
const _updateInterestsError = AppError(
    AppErrorCode.unexpected, "Les centres d'intérêt de ton proche n'ont pas pu être enregistrés. Réessaie.");
const _membersError =
    AppError(AppErrorCode.unexpected, "Les membres du cercle n'ont pas pu se charger. Réessaie.");
const _setPhoneSharedError =
    AppError(AppErrorCode.unexpected, "Ton choix de partage n'a pas pu être enregistré. Réessaie.");
const _circleMemberColumns =
    'id, profile_id, role, joined_at, phone_shared_with_elder, profiles(full_name, display_name)';
const _partialError = AppError(
  AppErrorCode.unexpected,
  "Ton proche est créé, mais ton rôle de principal n'a pas été enregistré. Il est dans ta liste : ne le recrée pas.",
);

// Les écritures du repository passent par ces trois fonctions, testées contre les
// noms de colonnes : n'écris pas une map en dur à leur place.

/// La ligne écrite dans `public.care_recipients` à la création. Sans ville, `city`
/// n'est pas envoyée.
Map<String, Object?> careRecipientInsertRow(
        {required String fullName, required String createdBy, required String? city, required List<String> interests}) =>
    {'full_name': fullName, 'created_by': createdBy, 'city': ?city, 'interests': interests};

/// Les colonnes écrites quand le cercle modifie la ville. `null` l'efface.
Map<String, Object?> careRecipientCityUpdate(String? city) => {'city': city};

/// Les colonnes écrites quand le cercle modifie les centres d'intérêt.
Map<String, Object?> careRecipientInterestsUpdate(List<String> interests) => {'interests': interests};

/// Transforme une ligne de `public.care_recipients` en [CareRecipient].
/// `city` et `interests` peuvent manquer : `linkedCareRecipient` ne les demande pas.
CareRecipient careRecipientFromRow(Map<String, dynamic> row) => CareRecipient(
      id: row['id'] as String,
      fullName: row['full_name'] as String,
      city: row['city'] as String?,
      interests: [for (final interest in (row['interests'] as List?) ?? const []) interest as String],
    );

/// Transforme une ligne de `public.circle_members`, avec son profil joint, en [CircleMember].
/// Un rôle inconnu lève une erreur, que `_guard` change en message pour l'utilisateur.
CircleMember circleMemberFromRow(Map<String, dynamic> row) {
  final role = CircleMemberRole.fromName(row['role'] as String?);
  if (role == null) throw FormatException('Rôle de membre inconnu : ${row['role']}');
  final profile = row['profiles'] as Map<String, dynamic>?;
  return CircleMember(
    id: row['id'] as String,
    profileId: row['profile_id'] as String,
    role: role,
    joinedAt: switch (row['joined_at']) { final String at => DateTime.parse(at), _ => null },
    fullName: _nonBlank(profile?['full_name'] as String?),
    displayName: _nonBlank(profile?['display_name'] as String?),
    phoneSharedWithElder: row['phone_shared_with_elder'] as bool? ?? false,
  );
}

String? _nonBlank(String? text) {
  final trimmed = text?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
