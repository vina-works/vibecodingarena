import 'package:vca_shared/vca_shared.dart';

import '../entities/activity.dart';
import '../entities/care_recipient_summary.dart';
import '../entities/registration.dart';

abstract interface class ActivityRepository {
  Future<Result<List<Activity>>> listCatalog({String? search, String? theme});

  Future<Result<List<Activity>>> listByOrganization(String organizationId);

  Future<Result<Activity>> createActivity({
    required String organizationId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    required int capacity,
    required String theme,
  });

  Future<Result<void>> deleteActivity(String activityId);

  Future<Result<Activity>> addActivityPhoto({
    required String activityId,
    required String photoUrl,
  });

  Future<Result<Activity>> uploadActivityPhoto({
    required String activityId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  });

  Future<Result<List<Registration>>> listRegistrationsForActivity(
    String activityId,
  );

  Future<Result<List<CareRecipientSummary>>> listMyCareRecipients();

  Future<Result<CareRecipientSummary>> createQuickCareRecipient({
    required String fullName,
  });

  Future<Result<List<Registration>>> listMyRegistrations();

  Future<Result<Registration>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  });

  Future<Result<Registration>> respondToProposal({
    required Registration registration,
    required bool accepted,
  });
}
