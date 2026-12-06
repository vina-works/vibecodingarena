/// API publique de la feature activities. Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart'
    show
        ActivitiesFeature,
        ActivitiesUseCases,
        ProposalUseCases,
        composeActivities,
        composeCancelVisit,
        composeListRecentVisits,
        composeListTodayAgenda,
        composeListUpcomingVisits,
        composeProposal;
export 'src/domain/entities/activity_proposal.dart';
export 'src/domain/entities/agenda_entry.dart';
export 'src/domain/entities/care_recipient_summary.dart';
export 'src/domain/entities/csv_activity_row.dart';
export 'src/domain/entities/managed_activity.dart';
export 'src/domain/entities/pending_visit.dart';
export 'src/domain/entities/registration_record.dart';
export 'src/domain/entities/upcoming_visit.dart';
export 'src/domain/repositories/activity_management_repository.dart';
export 'src/domain/repositories/proposal_repository.dart';
export 'src/domain/repositories/upcoming_visits_repository.dart';
export 'src/domain/usecases/answer_proposal.dart';
export 'src/domain/usecases/cancel_visit.dart';
export 'src/domain/usecases/list_my_pending_visits.dart';
export 'src/domain/usecases/list_recent_visits.dart';
export 'src/domain/usecases/list_today_agenda.dart';
export 'src/domain/usecases/list_upcoming_visits.dart';
export 'src/domain/usecases/load_proposal.dart';
export 'src/domain/usecases/withdraw_visit.dart';
export 'src/presentation/activities_catalog_page.dart';
export 'src/presentation/activities_controller.dart';
export 'src/presentation/family_registrations_page.dart';
export 'src/presentation/my_pending_visits_section.dart';
export 'src/presentation/organizer_space_page.dart';
export 'src/presentation/proposal_panel.dart';
export 'src/presentation/upcoming_visits_card.dart';
