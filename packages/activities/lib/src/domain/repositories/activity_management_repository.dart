import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient_summary.dart';
import '../entities/managed_activity.dart';
import '../entities/registration_record.dart';

abstract interface class ActivityManagementRepository {
  Future<Result<List<ManagedActivity>>> listCatalog({
    String? search,
    String? theme,
  });

  Future<Result<List<ManagedActivity>>> listByOrganization(
    String organizationId,
  );

  Future<Result<ManagedActivity>> createActivity({
    required String organizationId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    required int capacity,
    required String theme,
    bool stepFree = false,
    bool companionWelcome = true,
  });

  Future<Result<ManagedActivity>> updateActivity({
    required String activityId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    required int capacity,
    required String theme,
    required bool stepFree,
    required bool companionWelcome,
  });

  Future<Result<ManagedActivity>> cancelActivity(String activityId);

  Future<Result<void>> deleteActivity(String activityId);

  Future<Result<ManagedActivity>> addActivityPhoto({
    required String activityId,
    required String photoUrl,
  });

  Future<Result<ManagedActivity>> uploadActivityPhoto({
    required String activityId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  });

  Future<Result<List<RegistrationRecord>>> listRegistrationsForActivity(
    String activityId,
  );

  Future<Result<List<CareRecipientSummary>>> listMyCareRecipients();

  Future<Result<CareRecipientSummary>> createQuickCareRecipient({
    required String fullName,
  });

  Future<Result<List<RegistrationRecord>>> listMyRegistrations();

  Future<Result<RegistrationRecord>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  });

  Future<Result<RegistrationRecord>> respondToProposal({
    required RegistrationRecord registration,
    required bool accepted,
  });

  Future<Result<RegistrationRecord>> markAttendance({
    required String registrationId,
    required AttendanceStatus attendance,
    String? note,
  });
}
