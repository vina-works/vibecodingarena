/// API publique de la feature journal. Les apps et les autres features n'importent que ce fichier.
library;

export 'src/composition.dart'
    show
        JournalFeature,
        JournalUseCases,
        composeGetDailyRecap,
        composeJournal,
        composeLoadElderJournal;
export 'src/domain/entities/daily_recap.dart';
export 'src/domain/entities/ehpad_resident.dart';
export 'src/domain/entities/elder_journal.dart';
export 'src/domain/entities/journal_entry.dart';
export 'src/domain/repositories/journal_repository.dart';
export 'src/domain/usecases/get_daily_recap.dart';
export 'src/domain/usecases/load_elder_journal.dart' show LoadElderJournal;
export 'src/presentation/ehpad_journal_controller.dart';
export 'src/presentation/ehpad_journal_page.dart';
export 'src/presentation/elder_journal_page.dart';
