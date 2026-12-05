import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/organization.dart';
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
        final inserted = await _client
            .from('organizations')
            .insert({
              'name': name,
              'type': type.sqlValue,
              'address': address,
            })
            .select('id, name, type, address, created_at')
            .single();

        final newOrgId = inserted['id'] as String;
        await _client
            .from('profiles')
            .update({'organization_id': newOrgId}).eq('id', user.id);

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

  Future<String?> _myOrganizationId(String userId) async {
    final profile = await _client
        .from('profiles')
        .select('organization_id')
        .eq('id', userId)
        .maybeSingle();
    return profile?['organization_id'] as String?;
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

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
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
      if (e.code == '42501') {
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
