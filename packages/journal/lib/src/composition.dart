import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_elder_journal_repository.dart';
import 'data/repositories/supabase_journal_repository.dart';
import 'domain/repositories/journal_repository.dart';
import 'domain/usecases/create_journal_entry.dart';
import 'domain/usecases/get_daily_recap.dart';
import 'domain/usecases/list_ehpad_residents.dart';
import 'domain/usecases/list_journal_entries.dart';
import 'domain/usecases/load_elder_journal.dart';
import 'presentation/journal_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class JournalFeature {
  JournalFeature(this.client);

  final SupabaseClient client;

  late final ListJournalEntries _listJournalEntries = makeListJournalEntries(
    repository: SupabaseJournalRepository(client),
  );

  Widget page({required String careRecipientId}) => JournalPage(
    careRecipientId: careRecipientId,
    listJournalEntries: _listJournalEntries,
  );
}

/// Câblage complet du journal pour l'espace EHPAD partenaire (web).
class JournalUseCases {
  const JournalUseCases({
    required this.listEntries,
    required this.listEhpadResidents,
    required this.createEntry,
  });

  final ListJournalEntries listEntries;
  final ListEhpadResidents listEhpadResidents;
  final CreateJournalEntry createEntry;

  factory JournalUseCases.fromRepository(JournalRepository repository) =>
      JournalUseCases(
        listEntries: makeListJournalEntries(repository: repository),
        listEhpadResidents: makeListEhpadResidents(repository: repository),
        createEntry: makeCreateJournalEntry(repository: repository),
      );
}

JournalUseCases composeJournal(SupabaseClient client) =>
    JournalUseCases.fromRepository(SupabaseJournalRepository(client));

GetDailyRecap composeGetDailyRecap(SupabaseClient client) {
  final repository = SupabaseJournalRepository(client);
  return makeGetDailyRecap(
    listEntries: makeListJournalEntries(repository: repository),
  );
}

LoadElderJournal composeLoadElderJournal(SupabaseClient client) =>
    makeLoadElderJournal(repository: SupabaseElderJournalRepository(client));
