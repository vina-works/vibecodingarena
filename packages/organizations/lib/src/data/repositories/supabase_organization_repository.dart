import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/organization.dart';
import '../../domain/entities/organization_member.dart';
import '../../domain/repositories/organization_repository.dart';

class SupabaseOrganizationRepository implements OrganizationRepository {
  SupabaseOrganizationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<Organization?>> getMyOrganization() {
    return _guard(() async {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw const _UnauthenticatedError();
      }

      final orgId = await _myOrganizationId(user.id);
      if (orgId == null) return null;

      final row = await _client
          .from('organizations')
          .select('id, name, type, address, created_at')
          .eq('id', orgId)
          .maybeSingle();

      if (row == null) return null;
      return _mapOrganization(row);
    });
  }

  @override
  Future<Result<Organization>> saveMyOrganization({
    required String name,
    required OrganizationType type,
    required String address,
  }) {
    return _guard(() async {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw const _UnauthenticatedError();
      }

      final currentOrgId = await _myOrganizationId(user.id);
      if (currentOrgId == null) {
        final newOrgId = await _client.rpc(
          'create_organization',
          params: {
            'p_name': name,
            'p_type': type.sqlValue,
            'p_address': address,
          },
        ) as String;

        final inserted = await _client
            .from('organizations')
            .select('id, name, type, address, created_at')
            .eq('id', newOrgId)
            .single();

        return _mapOrganization(inserted);
      }

      final updated = await _client
          .from('organizations')
          .update({
            'name': name,
            'type': type.sqlValue,
            'address': address,
          })
          .eq('id', currentOrgId)
          .select('id, name, type, address, created_at')
          .single();

      return _mapOrganization(updated);
    });
  }

  @override
  Future<Result<List<OrganizationMember>>> listOrganizationStaff() {
    return _guard(() async {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw const _UnauthenticatedError();
      }

      final raw = await _client.rpc('list_organization_staff');
      if (raw is! List) return const [];
      final members = <OrganizationMember>[];
      for (final row in raw.whereType<Map<String, dynamic>>()) {
        members.add(await _mapMember(row));
      }
      return members;
    });
  }

  @override
  Future<Result<OrganizationMember>> addOrganizationStaff({
    required String email,
  }) {
    return _guard(() async {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw const _UnauthenticatedError();
      }

      final raw = await _client.rpc(
        'add_organization_staff_by_email',
        params: {'p_email': email},
      );
      if (raw is List && raw.isNotEmpty) {
        return await _mapMember(raw.first as Map<String, dynamic>);
      }
      if (raw is Map<String, dynamic>) {
        return await _mapMember(raw);
      }
      throw StateError('Empty response from add_organization_staff_by_email');
    });
  }

  @override
  Future<Result<void>> removeOrganizationStaff({
    required String profileId,
  }) {
    return _guard(
      () async {
        final user = _client.auth.currentUser;
        if (user == null) {
          throw const _UnauthenticatedError();
        }

        await _client.rpc(
          'remove_organization_staff',
          params: {'p_profile_id': profileId},
        );
      },
      p0002Error: const AppError(
        AppErrorCode.notFound,
        'Ce membre ne fait pas partie de ta structure.',
      ),
    );
  }

  Future<OrganizationMember> _mapMember(Map<String, dynamic> row) async {
    final photoPath = row['photo_path'] as String?;
    final photoUrl = await _signProfilePhoto(photoPath);
    return OrganizationMember(
      profileId: row['profile_id'] as String,
      displayName: row['display_name'] as String?,
      email: row['email'] as String,
      photoPath: photoPath,
      photoUrl: photoUrl,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }

  Future<String?> _signProfilePhoto(String? path) async {
    final clean = path?.trim() ?? '';
    if (clean.isEmpty) return null;
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    try {
      return await _client.storage
          .from('profile-photos')
          .createSignedUrl(clean, 3600);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _myOrganizationId(String userId) async {
    final row = await _client
        .from('organization_staff')
        .select('organization_id')
        .eq('profile_id', userId)
        .maybeSingle();
    return row?['organization_id'] as String?;
  }

  Organization _mapOrganization(Map<String, dynamic> row) {
    return Organization(
      id: row['id'] as String,
      name: row['name'] as String,
      type: OrganizationType.fromName(row['type'] as String?),
      address: row['address'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  Future<Result<T>> _guard<T>(
    Future<T> Function() action, {
    AppError? p0002Error,
  }) async {
    try {
      return Result.ok(await action());
    } on _UnauthenticatedError {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          'Connecte-toi pour gérer ta structure.',
        ),
      );
    } on PostgrestException catch (e) {
      if (e.code == 'P0002') {
        return Result.err(
          p0002Error ??
              const AppError(
                AppErrorCode.validation,
                'Aucun compte inscrit trouvé avec cet e-mail.',
              ),
        );
      }
      if (e.code == '23505') {
        return const Result.err(
          AppError(
            AppErrorCode.validation,
            "Ce compte fait déjà partie de l'équipe.",
          ),
        );
      }
      if (e.code == '42501') {
        if (e.message.contains('already attached')) {
          return const Result.err(
            AppError(
              AppErrorCode.forbidden,
              'Ce compte est déjà rattaché à une autre structure.',
            ),
          );
        }
        return const Result.err(
          AppError(
            AppErrorCode.forbidden,
            "Tu n'as pas les droits pour modifier cette structure.",
          ),
        );
      }
      return const Result.err(
        AppError(AppErrorCode.unexpected, 'Une erreur est survenue, réessaie.'),
      );
    } catch (_) {
      return const Result.err(
        AppError(AppErrorCode.unexpected, 'Une erreur est survenue, réessaie.'),
      );
    }
  }
}

class _UnauthenticatedError implements Exception {
  const _UnauthenticatedError();
}
