import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_activity_management_repository.dart';
import 'data/repositories/supabase_activity_repository.dart';
import 'data/repositories/supabase_agenda_repository.dart';
import 'data/repositories/supabase_proposal_repository.dart';
import 'data/repositories/supabase_registration_repository.dart';
import 'data/repositories/supabase_upcoming_visits_repository.dart';
import 'data/repositories/supabase_visit_cancellation_repository.dart';
import 'domain/entities/csv_activity_row.dart';
import 'data/repositories/supabase_suggestion_criteria_repository.dart';
import 'data/repositories/supabase_visit_repository.dart';
import 'domain/repositories/activity_management_repository.dart';
import 'domain/repositories/proposal_repository.dart';
import 'domain/usecases/add_activity_photo.dart';
import 'domain/usecases/answer_proposal.dart';
import 'domain/usecases/cancel_visit.dart';
import 'domain/usecases/cancel_activity.dart';
import 'domain/usecases/create_activity.dart';
import 'domain/usecases/create_quick_care_recipient.dart';
import 'domain/usecases/csv_activity_parser.dart';
import 'domain/usecases/delete_activity.dart';
import 'domain/usecases/list_activities.dart';
import 'domain/usecases/list_activity_registrations.dart';
import 'domain/usecases/list_catalog_activities.dart';
import 'domain/usecases/list_my_care_recipients.dart';
import 'domain/usecases/list_my_registrations.dart';
import 'domain/usecases/list_organization_activities.dart';
import 'domain/usecases/list_my_pending_visits.dart';
import 'domain/usecases/list_past_activities.dart';
import 'domain/usecases/list_recent_visits.dart';
import 'domain/usecases/list_today_agenda.dart';
import 'domain/usecases/list_upcoming_visits.dart';
import 'domain/usecases/load_proposal.dart';
import 'domain/usecases/load_suggestion_criteria.dart';
import 'domain/usecases/mark_attendance.dart';
import 'domain/usecases/propose_activity.dart';
import 'domain/usecases/propose_managed_activity.dart';
import 'domain/usecases/propose_visit.dart';
import 'domain/usecases/respond_to_proposal.dart';
import 'domain/usecases/update_activity.dart';
import 'domain/usecases/withdraw_visit.dart';
import 'domain/usecases/upload_activity_photo.dart';
import 'presentation/activities_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class ActivitiesFeature {
  ActivitiesFeature(this.client);

  final SupabaseClient client;

  late final _repository = SupabaseActivityRepository(client);
  late final ListActivities _listActivities = makeListActivities(repository: _repository);
  late final ListPastActivities _listPastActivities = makeListPastActivities(repository: _repository);
  late final ProposeActivity _proposeActivity =
      makeProposeActivity(repository: SupabaseRegistrationRepository(client));
  late final ProposeVisit _proposeVisit = makeProposeVisit(repository: _visitRepository);
  late final _visitRepository = SupabaseVisitRepository(client);
  late final ListMyPendingVisits _listMyPendingVisits =
      makeListMyPendingVisits(repository: _visitRepository);
  late final WithdrawVisit _withdrawVisit =
      makeWithdrawVisit(repository: _visitRepository);
  late final LoadSuggestionCriteria _loadSuggestionCriteria =
      makeLoadSuggestionCriteria(repository: SupabaseSuggestionCriteriaRepository(client));

  Widget page({required String? careRecipientId}) => ActivitiesPage(
        careRecipientId: careRecipientId,
        listActivities: _listActivities,
        listPastActivities: _listPastActivities,
        proposeActivity: _proposeActivity,
        proposeVisit: _proposeVisit,
        listMyPendingVisits: _listMyPendingVisits,
        withdrawVisit: _withdrawVisit,
        loadSuggestionCriteria: _loadSuggestionCriteria,
      );
}

typedef ParseCsvActivities = CsvParseResult Function(String rawCsv);

/// Câblage complet pour la gestion structure et catalogue Web.
class ActivitiesUseCases {
  const ActivitiesUseCases({
    required this.listCatalog,
    required this.listByOrganization,
    required this.createActivity,
    required this.updateActivity,
    required this.cancelActivity,
    required this.deleteActivity,
    required this.addActivityPhoto,
    required this.uploadActivityPhoto,
    required this.listRegistrationsForActivity,
    required this.listMyCareRecipients,
    required this.createQuickCareRecipient,
    required this.listMyRegistrations,
    required this.proposeActivity,
    required this.respondToProposal,
    required this.markAttendance,
    this.parseCsv = parseActivitiesCsv,
  });

  final ListCatalogActivities listCatalog;
  final ListOrganizationActivities listByOrganization;
  final CreateActivity createActivity;
  final UpdateActivity updateActivity;
  final CancelActivity cancelActivity;
  final DeleteActivity deleteActivity;
  final AddActivityPhoto addActivityPhoto;
  final UploadActivityPhoto uploadActivityPhoto;
  final ListActivityRegistrations listRegistrationsForActivity;
  final ListMyCareRecipients listMyCareRecipients;
  final CreateQuickCareRecipient createQuickCareRecipient;
  final ListMyRegistrations listMyRegistrations;
  final ProposeManagedActivity proposeActivity;
  final RespondToProposal respondToProposal;
  final MarkAttendance markAttendance;
  final ParseCsvActivities parseCsv;

  factory ActivitiesUseCases.fromRepository(
    ActivityManagementRepository repository,
  ) =>
      ActivitiesUseCases(
        listCatalog: makeListCatalogActivities(repository: repository),
        listByOrganization: makeListOrganizationActivities(
          repository: repository,
        ),
        createActivity: makeCreateActivity(repository: repository),
        updateActivity: makeUpdateActivity(repository: repository),
        cancelActivity: makeCancelActivity(repository: repository),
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
        proposeActivity: makeProposeManagedActivity(repository: repository),
        respondToProposal: makeRespondToProposal(repository: repository),
        markAttendance: makeMarkAttendance(repository: repository),
      );
}

ActivitiesUseCases composeActivities(SupabaseClient client) =>
    ActivitiesUseCases.fromRepository(
      SupabaseActivityManagementRepository(client),
    );

/// Câblage de l'écran de proposition de l'app Aîné (AIN-04, #34).
class ProposalUseCases {
  const ProposalUseCases({
    required this.loadProposal,
    required this.answerProposal,
  });

  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;

  factory ProposalUseCases.fromRepository(ProposalRepository repository) =>
      ProposalUseCases(
        loadProposal: makeLoadProposal(repository: repository),
        answerProposal: makeAnswerProposal(repository: repository),
      );
}

ProposalUseCases composeProposal(SupabaseClient client) =>
    ProposalUseCases.fromRepository(SupabaseProposalRepository(client));

/// Câblage de la carte « Prochaines visites » de l'app Aîné (AIN-06, #36).
ListUpcomingVisits composeListUpcomingVisits(SupabaseClient client) =>
    makeListUpcomingVisits(repository: SupabaseUpcomingVisitsRepository(client));

/// Câblage de ce qui est prévu aujourd'hui pour la personne aidée, activités et
/// visites acceptées : le récap vocal de la journée le lit (#36).
ListTodayAgenda composeListTodayAgenda(SupabaseClient client) =>
    makeListTodayAgenda(repository: SupabaseAgendaRepository(client));

/// Câblage des visites passées affichées dans « Les nouvelles » de l'app Aîné
/// (#36).
ListRecentVisits composeListRecentVisits(SupabaseClient client) =>
    makeListRecentVisits(repository: SupabaseAgendaRepository(client));

/// Câblage du bouton « Annuler la visite » de l'app Aîné (AIN-06, #36).
CancelVisit composeCancelVisit(SupabaseClient client) =>
    makeCancelVisit(repository: SupabaseVisitCancellationRepository(client));
