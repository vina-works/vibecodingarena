import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/app_notification.dart';
import '../../domain/notification_rules.dart';
import '../../domain/repositories/notification_repository.dart';

class SupabaseNotificationRepository implements NotificationRepository {
  SupabaseNotificationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<List<AppNotification>>> listNotifications() {
    return _guard(() async {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw const _UnauthenticatedError();
      }

      final circleIds = await _myCareRecipientIds(user.id);
      final familyInputs = <FamilyRegistrationAlertInput>[];

      if (circleIds.isNotEmpty) {
        final regRows = await _client
            .from('registrations')
            .select(
              'id, status, task_id, created_at, care_recipients(full_name), '
              'activities(title, starts_at, photos, type), '
              'tasks(assigned_to, status)',
            )
            .inFilter('care_recipient_id', circleIds);

        for (final row in regRows) {
          final cr = row['care_recipients'];
          final act = row['activities'];
          final task = row['tasks'];
          final crMap =
              cr is Map<String, dynamic> ? cr : const <String, dynamic>{};
          final actMap =
              act is Map<String, dynamic> ? act : const <String, dynamic>{};
          final taskMap =
              task is Map<String, dynamic> ? task : const <String, dynamic>{};

          // Une visite (#36) se reçoit, elle ne s'accompagne pas. Ces alertes sont
          // celles des activités : « sans accompagnateur », photos à publier,
          // réponse attendue, activités à venir. Une visite n'en déclenche
          // aucune ici ; ses alertes viendront avec l'agenda de la personne
          // aidée (PR 3 de #36).
          if (actMap['type'] == 'visite') continue;

          final photos = actMap['photos'] is List
              ? (actMap['photos'] as List).length
              : 0;
          final startsRaw = actMap['starts_at'] as String?;
          final createdAt =
              DateTime.parse(row['created_at'] as String).toLocal();
          final hasEscort = taskMap['assigned_to'] != null ||
              taskMap['status'] == 'pris_en_charge' ||
              taskMap['status'] == 'fait';

          familyInputs.add(
            FamilyRegistrationAlertInput(
              registrationId: row['id'] as String,
              activityTitle: (actMap['title'] as String?) ?? 'Activité',
              careRecipientName: (crMap['full_name'] as String?) ?? 'Proche',
              startsAt: startsRaw != null
                  ? DateTime.parse(startsRaw).toLocal()
                  : createdAt,
              status: (row['status'] as String?) ?? 'proposee',
              photosCount: photos,
              createdAt: createdAt,
              hasAssignedEscort: hasEscort,
            ),
          );
        }
      }

      final organizerInputs = <OrganizerActivityAlertInput>[];
      final staff = await _client
          .from('organization_staff')
          .select('organization_id')
          .eq('profile_id', user.id)
          .maybeSingle();
      final orgId = staff?['organization_id'] as String?;

      if (orgId != null) {
        final actRows = await _client
            .from('activities')
            .select('id, title, starts_at, capacity, registrations(status)')
            .eq('organization_id', orgId)
            // Une visite proposée par la structure (#36) n'a ni places ni alerte de remplissage.
            .eq('type', 'activite');

        for (final row in actRows) {
          final regs = row['registrations'];
          var activeCount = 0;
          if (regs is List) {
            for (final item in regs) {
              if (item is Map<String, dynamic> && item['status'] != 'refusee') {
                activeCount++;
              }
            }
          }
          organizerInputs.add(
            OrganizerActivityAlertInput(
              activityId: row['id'] as String,
              title: row['title'] as String,
              startsAt: DateTime.parse(row['starts_at'] as String).toLocal(),
              capacity: (row['capacity'] as num?)?.toInt(),
              activeRegistrationsCount: activeCount,
            ),
          );
        }
      }

      return buildNotificationsFromSnapshot(
        now: DateTime.now(),
        familyRegistrations: familyInputs,
        organizerActivities: organizerInputs,
        hasFamilyCircle: circleIds.isNotEmpty,
      );
    });
  }

  Future<List<String>> _myCareRecipientIds(String userId) async {
    final ids = <String>{};
    // Une invitation en attente ne compte pas comme adhésion au cercle.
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

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on _UnauthenticatedError {
      return const Result.err(
        AppError(
          AppErrorCode.unauthenticated,
          'Connecte-toi pour voir tes notifications.',
        ),
      );
    } on PostgrestException {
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
