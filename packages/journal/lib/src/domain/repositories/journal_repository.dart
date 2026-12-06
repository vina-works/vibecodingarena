import 'package:vca_shared/vca_shared.dart';

import '../entities/ehpad_resident.dart';
import '../entities/journal_entry.dart';

/// Contrat que la couche data doit implémenter. Le domain ne connaît pas Supabase.
abstract interface class JournalRepository {
  /// Entrées du journal de la personne aidée que l'utilisateur a le droit de voir.
  /// La base filtre (RLS) : un compte hors du cercle et de l'EHPAD reçoit une liste vide.
  Future<Result<List<JournalEntry>>> listJournalEntries({required String careRecipientId});

  /// Résidents rattachés à l'EHPAD (`care_recipients.ehpad_id`).
  Future<Result<List<EhpadResident>>> listEhpadResidents({required String ehpadId});

  /// Publie une nouvelle dans le journal d'un résident de l'EHPAD.
  Future<Result<JournalEntry>> createJournalEntry({
    required String ehpadId,
    required String careRecipientId,
    required String content,
    String? title,
    String? mood,
    String? meal,
    required DateTime entryDate,
  });
}
