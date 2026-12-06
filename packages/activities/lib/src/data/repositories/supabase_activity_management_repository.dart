import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/care_recipient_summary.dart';
import '../../domain/entities/managed_activity.dart';
import '../../domain/entities/registration_record.dart';
import '../../domain/repositories/activity_management_repository.dart';
import 'supabase_activity_repository.dart' show ordinaryActivityType;

class SupabaseActivityManagementRepository
    implements ActivityManagementRepository {
  SupabaseActivityManagementRepository(this._client);

  final SupabaseClient _client;

  static const _activitySelect =
      'id, organization_id, title, description, starts_at, ends_at, location, '
      'capacity, theme, photos, step_free, companion_welcome, cancelled_at, '
      'price_type, price_eur, registration_url, source_url, '
      'created_at, organizations(name, type), registrations(status)';

  static const _registrationSelect =
      'id, activity_id, care_recipient_id, registered_by, task_id, status, '
      'attendance, attendance_note, created_at, care_recipients(full_name), '
      'activities(title, starts_at, ends_at, location, photos)';

  static const _organizerRegistrationSelect =
      'id, activity_id, care_recipient_id, registered_by, task_id, status, '
      'attendance, attendance_note, created_at, '
      'activities(title, starts_at, ends_at, location, photos)';

  @override
  Future<Result<List<ManagedActivity>>> listCatalog({
    String? search,
    String? theme,
  }) {
    return _guard(() async {
      _requireUser();
      var query = _client
          .from('activities')
          .select(_activitySelect)
          .eq('type', ordinaryActivityType);
      if (theme != null && theme.isNotEmpty) {
        query = query.eq('theme', theme);
      }
      final rows = await query.order('starts_at', ascending: true);
      final activities = rows.map(_mapActivity).toList();
      if (search == null || search.isEmpty) return activities;

      final q = search.toLowerCase();
      return activities
          .where(
            (a) =>
                a.title.toLowerCase().contains(q) ||
                a.location.toLowerCase().contains(q) ||
                a.organizationName.toLowerCase().contains(q) ||
                a.theme.toLowerCase().contains(q),
          )
          .toList();
    });
  }

  @override
  Future<Result<List<ManagedActivity>>> listByOrganization(
    String organizationId,
  ) {
    return _guard(() async {
      _requireUser();
      final rows = await _client
          .from('activities')
          .select(_activitySelect)
          .eq('organization_id', organizationId)
          .eq('type', ordinaryActivityType)
          .order('starts_at', ascending: true);
      return rows.map(_mapActivity).toList();
    });
  }

  @override
  Future<Result<ManagedActivity>> createActivity({
    required String organizationId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    int? capacity,
    required String theme,
    bool stepFree = false,
    bool companionWelcome = true,
  }) {
    return _guard(() async {
      _requireUser();
      final row = await _client
          .from('activities')
          .insert({
            'organization_id': organizationId,
            'title': title,
            'description': description,
            'starts_at': startsAt.toUtc().toIso8601String(),
            'ends_at': endsAt.toUtc().toIso8601String(),
            'location': location,
            'capacity': capacity,
            'theme': theme,
            'step_free': stepFree,
            'companion_welcome': companionWelcome,
          })
          .select(_activitySelect)
          .single();
      return _mapActivity(row);
    });
  }

  @override
  Future<Result<ManagedActivity>> updateActivity({
    required String activityId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    int? capacity,
    required String theme,
    required bool stepFree,
    required bool companionWelcome,
  }) {
    return _guard(() async {
      _requireUser();
      final row = await _client
          .from('activities')
          .update({
            'title': title,
            'description': description,
            'starts_at': startsAt.toUtc().toIso8601String(),
            'ends_at': endsAt.toUtc().toIso8601String(),
            'location': location,
            'capacity': capacity,
            'theme': theme,
            'step_free': stepFree,
            'companion_welcome': companionWelcome,
          })
          .eq('id', activityId)
          .select(_activitySelect)
          .single();
      return _mapActivity(row);
    });
  }

  @override
  Future<Result<ManagedActivity>> cancelActivity(String activityId) {
    return _guard(() async {
      _requireUser();
      final row = await _client
          .from('activities')
          .update({'cancelled_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', activityId)
          .select(_activitySelect)
          .single();
      return _mapActivity(row);
    });
  }

  @override
  Future<Result<void>> deleteActivity(String activityId) {
    return _guard(() async {
      _requireUser();
      await _client.from('activities').delete().eq('id', activityId);
    });
  }

  @override
  Future<Result<ManagedActivity>> addActivityPhoto({
    required String activityId,
    required String photoUrl,
  }) {
    return _guard(() async {
      _requireUser();
      final existing = await _client
          .from('activities')
          .select('photos')
          .eq('id', activityId)
          .single();
      final current = _stringList(existing['photos']);
      final updated = [...current, photoUrl];

      final row = await _client
          .from('activities')
          .update({'photos': updated})
          .eq('id', activityId)
          .select(_activitySelect)
          .single();
      return _mapActivity(row);
    });
  }

  @override
  Future<Result<ManagedActivity>> uploadActivityPhoto({
    required String activityId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) {
    return _guard(() async {
      _requireUser();
      final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path =
          '$activityId/${DateTime.now().millisecondsSinceEpoch}_$sanitized';

      await _client.storage.from('activity-photos').uploadBinary(
            path,
            Uint8List.fromList(bytes),
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );

      final publicUrl =
          _client.storage.from('activity-photos').getPublicUrl(path);

      final existing = await _client
          .from('activities')
          .select('photos')
          .eq('id', activityId)
          .single();
      final current = _stringList(existing['photos']);
      final updated = [...current, publicUrl];

      final row = await _client
          .from('activities')
          .update({'photos': updated})
          .eq('id', activityId)
          .select(_activitySelect)
          .single();
      return _mapActivity(row);
    });
  }

  @override
  Future<Result<List<RegistrationRecord>>> listRegistrationsForActivity(
    String activityId,
  ) {
    return _guard(() async {
      _requireUser();
      final rows = await _client
          .from('registrations')
          .select(_organizerRegistrationSelect)
          .eq('activity_id', activityId)
          .order('created_at', ascending: true);

      final infoById = await _careRecipientInfoById(activityId);

      return rows.map((row) {
        final info = infoById[row['care_recipient_id'] as String?];
        return _mapRegistration(
          row,
          careRecipientNameOverride: info?.fullName,
          careRecipientPhotoUrlOverride: info?.photoUrl,
        );
      }).toList();
    });
  }

  Future<Map<String, ({String fullName, String? photoUrl})>>
      _careRecipientInfoById(String activityId) async {
    final namesRaw = await _client.rpc(
      'registered_care_recipient_names',
      params: {'p_activity_id': activityId},
    );
    final infoById = <String, ({String fullName, String? photoUrl})>{};
    if (namesRaw is List) {
      for (final entry in namesRaw) {
        if (entry is Map<String, dynamic>) {
          final id = entry['care_recipient_id'] as String?;
          final fullName = entry['full_name'] as String?;
          if (id != null && fullName != null) {
            final photoUrl =
                await _signProfilePhoto(entry['photo_path'] as String?);
            infoById[id] = (fullName: fullName, photoUrl: photoUrl);
          }
        }
      }
    }
    return infoById;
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

  @override
  Future<Result<List<CareRecipientSummary>>> listMyCareRecipients() {
    return _guard(() async {
      final user = _requireUser();
      final byId = <String, CareRecipientSummary>{};

      // Une invitation en attente ne donne pas accès au cercle en base.
      final memberRows = await _client
          .from('circle_members')
          .select('care_recipients(id, full_name, interests)')
          .eq('profile_id', user.id)
          .not('joined_at', 'is', null);

      for (final row in memberRows) {
        final cr = row['care_recipients'];
        if (cr is Map<String, dynamic>) {
          final summary = _mapCareRecipient(cr);
          byId[summary.id] = summary;
        }
      }

      final createdRows = await _client
          .from('care_recipients')
          .select('id, full_name, interests')
          .eq('created_by', user.id);

      for (final cr in createdRows) {
        final summary = _mapCareRecipient(cr);
        byId[summary.id] = summary;
      }

      final list = byId.values.toList()
        ..sort((a, b) => a.fullName.compareTo(b.fullName));
      return list;
    });
  }

  @override
  Future<Result<CareRecipientSummary>> createQuickCareRecipient({
    required String fullName,
  }) {
    return _guard(() async {
      final user = _requireUser();
      final inserted = await _client
          .from('care_recipients')
          .insert({
            'full_name': fullName,
            'created_by': user.id,
          })
          .select('id, full_name, interests')
          .single();

      final careRecipientId = inserted['id'] as String;
      await _client.from('circle_members').insert({
        'care_recipient_id': careRecipientId,
        'profile_id': user.id,
        'role': 'principal',
        'joined_at': DateTime.now().toUtc().toIso8601String(),
      });

      return _mapCareRecipient(inserted);
    });
  }

  @override
  Future<Result<List<RegistrationRecord>>> listMyRegistrations() {
    return _guard(() async {
      final user = _requireUser();
      final circleIds = await _myCareRecipientIds(user.id);
      if (circleIds.isEmpty) return const [];

      final rows = await _client
          .from('registrations')
          .select(_registrationSelect)
          .inFilter('care_recipient_id', circleIds)
          .order('created_at', ascending: false);
      return rows.map(_mapRegistration).toList();
    });
  }

  @override
  Future<Result<RegistrationRecord>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  }) {
    return _guard(() async {
      final user = _requireUser();
      final row = await _client
          .from('registrations')
          .insert({
            'activity_id': activityId,
            'care_recipient_id': careRecipientId,
            'registered_by': user.id,
            'status': RegistrationStatus.proposee.sqlValue,
          })
          .select(_registrationSelect)
          .single();
      return _mapRegistration(row);
    });
  }

  @override
  Future<Result<RegistrationRecord>> respondToProposal({
    required RegistrationRecord registration,
    required bool accepted,
  }) {
    return _guard(() async {
      _requireUser();
      // Le déclencheur SQL crée automatiquement la tâche accompagnement
      // et renseigne task_id lorsque le statut passe à acceptee.
      final row = await _client
          .from('registrations')
          .update({
            'status': accepted
                ? RegistrationStatus.acceptee.sqlValue
                : RegistrationStatus.refusee.sqlValue,
          })
          .eq('id', registration.id)
          .select(_registrationSelect)
          .single();
      return _mapRegistration(row);
    });
  }

  @override
  Future<Result<RegistrationRecord>> markAttendance({
    required String registrationId,
    required AttendanceStatus attendance,
    String? note,
  }) {
    return _guard(() async {
      _requireUser();
      await _client.rpc(
        'mark_registration_attendance',
        params: {
          'p_registration_id': registrationId,
          'p_attendance': attendance.sqlValue,
          'p_note': note,
        },
      );

      final row = await _client
          .from('registrations')
          .select(_organizerRegistrationSelect)
          .eq('id', registrationId)
          .single();
      final infoById =
          await _careRecipientInfoById(row['activity_id'] as String);
      final info = infoById[row['care_recipient_id'] as String?];
      return _mapRegistration(
        row,
        careRecipientNameOverride: info?.fullName,
        careRecipientPhotoUrlOverride: info?.photoUrl,
      );
    });
  }

  Future<List<String>> _myCareRecipientIds(String userId) async {
    final ids = <String>{};
    // Une invitation en attente ne donne pas accès au cercle en base.
    final memberRows = await _client
        .from('circle_members')
        .select('care_recipient_id')
        .eq('profile_id', userId)
        .not('joined_at', 'is', null);
    for (final r in memberRows) {
      final id = r['care_recipient_id'] as String?;
      if (id != null) ids.add(id);
    }

    final createdRows = await _client
        .from('care_recipients')
        .select('id')
        .eq('created_by', userId);
    for (final r in createdRows) {
      final id = r['id'] as String?;
      if (id != null) ids.add(id);
    }
    return ids.toList();
  }

  User _requireUser() {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const _UnauthenticatedError();
    }
    return user;
  }

  CareRecipientSummary _mapCareRecipient(Map<String, dynamic> row) {
    return CareRecipientSummary(
      id: row['id'] as String,
      fullName: row['full_name'] as String,
      interests: _stringList(row['interests']),
    );
  }

  ManagedActivity _mapActivity(Map<String, dynamic> row) {
    final org = row['organizations'];
    final orgMap = org is Map<String, dynamic> ? org : const <String, dynamic>{};
    final regs = row['registrations'];
    var activeCount = 0;
    if (regs is List) {
      for (final item in regs) {
        if (item is Map<String, dynamic> && item['status'] != 'refusee') {
          activeCount++;
        }
      }
    }

    final cancelledRaw = row['cancelled_at'] as String?;

    return ManagedActivity(
      id: row['id'] as String,
      organizationId: row['organization_id'] as String,
      organizationName: (orgMap['name'] as String?) ?? 'Structure partenaire',
      organizationType: (orgMap['type'] as String?) ?? 'association',
      title: row['title'] as String,
      description: (row['description'] as String?) ?? '',
      startsAt: DateTime.parse(row['starts_at'] as String).toLocal(),
      endsAt: DateTime.parse(row['ends_at'] as String).toLocal(),
      location: row['location'] as String,
      capacity: (row['capacity'] as num?)?.toInt(),
      registeredCount: activeCount,
      theme: row['theme'] as String,
      photos: _stringList(row['photos']),
      stepFree: (row['step_free'] as bool?) ?? false,
      companionWelcome: (row['companion_welcome'] as bool?) ?? true,
      cancelledAt: cancelledRaw != null
          ? DateTime.parse(cancelledRaw).toLocal()
          : null,
      priceType: row['price_type'] as String?,
      priceEur: (row['price_eur'] as num?)?.toDouble(),
      registrationUrl: row['registration_url'] as String?,
      sourceUrl: row['source_url'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }

  RegistrationRecord _mapRegistration(
    Map<String, dynamic> row, {
    String? careRecipientNameOverride,
    String? careRecipientPhotoUrlOverride,
  }) {
    final cr = row['care_recipients'];
    final crMap = cr is Map<String, dynamic> ? cr : const <String, dynamic>{};
    final act = row['activities'];
    final actMap = act is Map<String, dynamic> ? act : const <String, dynamic>{};

    final startsRaw = actMap['starts_at'] as String?;
    final endsRaw = actMap['ends_at'] as String?;
    final createdAt = DateTime.parse(row['created_at'] as String).toLocal();

    return RegistrationRecord(
      id: row['id'] as String,
      activityId: row['activity_id'] as String,
      activityTitle: (actMap['title'] as String?) ?? 'Activité',
      activityStartsAt: startsRaw != null
          ? DateTime.parse(startsRaw).toLocal()
          : createdAt,
      activityEndsAt: endsRaw != null
          ? DateTime.parse(endsRaw).toLocal()
          : createdAt,
      activityLocation: (actMap['location'] as String?) ?? '',
      activityPhotos: _stringList(actMap['photos']),
      careRecipientId: row['care_recipient_id'] as String,
      careRecipientName: careRecipientNameOverride ??
          (crMap['full_name'] as String?) ??
          'Proche',
      careRecipientPhotoUrl: careRecipientPhotoUrlOverride,
      registeredBy: row['registered_by'] as String?,
      taskId: row['task_id'] as String?,
      status: RegistrationStatus.fromName(row['status'] as String?),
      attendance: AttendanceStatus.fromName(row['attendance'] as String?),
      attendanceNote: row['attendance_note'] as String?,
      createdAt: createdAt,
    );
  }

  List<String> _stringList(Object? raw) {
    if (raw is List) {
      return raw.whereType<String>().toList();
    }
    return const [];
  }

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on _UnauthenticatedError {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          'Connecte-toi pour accéder aux activités.',
        ),
      );
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        return const Result.err(
          AppError(
            AppErrorCode.conflict,
            'Ce proche a déjà reçu une proposition pour cette activité.',
          ),
        );
      }
      if (e.code == '42501') {
        return const Result.err(
          AppError(
            AppErrorCode.forbidden,
            "Tu n'as pas les droits pour effectuer cette action.",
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
