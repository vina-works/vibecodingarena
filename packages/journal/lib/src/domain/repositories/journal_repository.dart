import 'package:vca_shared/vca_shared.dart';

import '../entities/journal_entry.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class JournalRepository {
  /// Entrées du journal de la personne aidée que l'utilisateur a le droit de voir.
  /// La base filtre (RLS) : un compte hors du cercle et de l'EHPAD reçoit une liste vide.
  Future<Result<List<JournalEntry>>> listJournalEntries({required String careRecipientId});
}
