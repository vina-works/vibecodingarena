/// API publique de la feature Carnet du mois (`vca_recap`).
/// Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart' show RecapUseCases, composeRecap;
export 'src/domain/entities/monthly_recap.dart'
    show
        MonthlyRecap,
        RecapResident,
        RecapSummaryStats,
        formatFrenchPeriodMonth,
        isValidPeriodMonth,
        monthlyRecapFromRow,
        previousPeriodMonth,
        recentPeriodMonths;
export 'src/domain/repositories/recap_repository.dart' show RecapRepository;
export 'src/domain/usecases/generate_monthly_recap.dart'
    show GenerateMonthlyRecap, makeGenerateMonthlyRecap;
export 'src/domain/usecases/get_recap_download_url.dart'
    show GetRecapDownloadUrl, makeGetRecapDownloadUrl;
export 'src/domain/usecases/list_ehpad_recap_residents.dart'
    show ListEhpadRecapResidents, makeListEhpadRecapResidents;
export 'src/domain/usecases/list_monthly_recaps.dart'
    show ListMonthlyRecaps, makeListMonthlyRecaps;
export 'src/presentation/ehpad_recaps_page.dart' show EhpadRecapsPage;
export 'src/presentation/monthly_recaps_section.dart' show MonthlyRecapsSection;
export 'src/presentation/recap_controller.dart'
    show RecapController, RecapUrlOpener;
