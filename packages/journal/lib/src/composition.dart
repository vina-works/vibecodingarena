import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_journal_repository.dart';
import 'domain/usecases/list_journal_entries.dart';
import 'presentation/journal_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class JournalFeature {
  JournalFeature(this.client);

  final SupabaseClient client;

  late final ListJournalEntries _listJournalEntries =
      makeListJournalEntries(repository: SupabaseJournalRepository(client));

  Widget page({required String careRecipientId}) => JournalPage(
        careRecipientId: careRecipientId,
        listJournalEntries: _listJournalEntries,
      );
}
