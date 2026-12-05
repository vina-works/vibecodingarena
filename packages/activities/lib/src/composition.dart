import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_activity_repository.dart';
import 'domain/repositories/activity_repository.dart';
import 'domain/usecases/add_activity_photo.dart';
import 'domain/usecases/create_activity.dart';
import 'domain/usecases/create_quick_care_recipient.dart';
import 'domain/usecases/delete_activity.dart';
import 'domain/usecases/list_activity_registrations.dart';
import 'domain/usecases/list_catalog_activities.dart';
import 'domain/usecases/list_my_care_recipients.dart';
import 'domain/usecases/list_my_registrations.dart';
import 'domain/usecases/list_organization_activities.dart';
import 'domain/usecases/propose_activity.dart';
import 'domain/usecases/respond_to_proposal.dart';
import 'domain/usecases/upload_activity_photo.dart';

/// Seul fichier de la feature qui connaît les use cases ET la data.
class ActivitiesUseCases {
  const ActivitiesUseCases({
    required this.listCatalog,
    required this.listByOrganization,
    required this.createActivity,
    required this.deleteActivity,
    required this.addActivityPhoto,
    required this.uploadActivityPhoto,
    required this.listRegistrationsForActivity,
    required this.listMyCareRecipients,
    required this.createQuickCareRecipient,
    required this.listMyRegistrations,
    required this.proposeActivity,
    required this.respondToProposal,
  });

  final ListCatalogActivities listCatalog;
  final ListOrganizationActivities listByOrganization;
  final CreateActivity createActivity;
  final DeleteActivity deleteActivity;
  final AddActivityPhoto addActivityPhoto;
  final UploadActivityPhoto uploadActivityPhoto;
  final ListActivityRegistrations listRegistrationsForActivity;
  final ListMyCareRecipients listMyCareRecipients;
  final CreateQuickCareRecipient createQuickCareRecipient;
  final ListMyRegistrations listMyRegistrations;
  final ProposeActivity proposeActivity;
  final RespondToProposal respondToProposal;

  factory ActivitiesUseCases.fromRepository(ActivityRepository repository) =>
      ActivitiesUseCases(
        listCatalog: makeListCatalogActivities(repository: repository),
        listByOrganization: makeListOrganizationActivities(
          repository: repository,
        ),
        createActivity: makeCreateActivity(repository: repository),
        deleteActivity: makeDeleteActivity(repository: repository),
        addActivityPhoto: makeAddActivityPhoto(repository: repository),
        uploadActivityPhoto: makeUploadActivityPhoto(repository: repository),
        listRegistrationsForActivity: makeListActivityRegistrations(
          repository: repository,
        ),
        listMyCareRecipients: makeListMyCareRecipients(repository: repository),
        createQuickCareRecipient: makeCreateQuickCareRecipient(
          repository: repository,
        ),
        listMyRegistrations: makeListMyRegistrations(repository: repository),
        proposeActivity: makeProposeActivity(repository: repository),
        respondToProposal: makeRespondToProposal(repository: repository),
      );
}

ActivitiesUseCases composeActivities(SupabaseClient client) =>
    ActivitiesUseCases.fromRepository(SupabaseActivityRepository(client));
