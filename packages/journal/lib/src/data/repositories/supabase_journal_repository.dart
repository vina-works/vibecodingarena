import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/journal_entry.dart';
import '../../domain/repositories/journal_repository.dart';

class SupabaseJournalRepository implements JournalRepository {
  SupabaseJournalRepository(this._client);

  final SupabaseClient _client;

  /// La RLS (`journal_entries_select`) ne laisse passer que les entrées d'un
  /// proche dont l'utilisateur est membre du cercle, ou de son EHPAD : le filtre
  /// ci-dessous choisit la personne aidée, il ne protège rien.
  @override
  Future<Result<List<JournalEntry>>> listJournalEntries({required String careRecipientId}) async {
    try {
      final rows = await _client
          .from('journal_entries')
          .select('id, care_recipient_id, content, mood, meal, entry_date, created_at')
          .eq('care_recipient_id', careRecipientId)
          .order('entry_date', ascending: false)
          .order('created_at', ascending: false);
      return Result.ok([for (final row in rows) journalEntryFromRow(row)]);
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        return const Result.err(
          AppError(AppErrorCode.forbidden, "Tu n'as pas accès à ce journal."),
        );
      }
      return const Result.err(_unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }
}

const _unexpected = AppError(
  AppErrorCode.unexpected,
  "Le journal n'a pas pu se charger. Réessaie.",
);

/// Transforme une ligne de `public.journal_entries` en [JournalEntry]. Lève une
/// exception sur une ligne illisible : [SupabaseJournalRepository.listJournalEntries]
/// la change en erreur.
JournalEntry journalEntryFromRow(Map<String, dynamic> row) => JournalEntry(
      id: row['id'] as String,
      careRecipientId: row['care_recipient_id'] as String,
      content: row['content'] as String,
      mood: _filledOrNull(row['mood']),
      meal: _filledOrNull(row['meal']),
      // `entry_date` est une date sans heure (« 2026-12-05 ») : elle se lit en
      // jour local, sans passer par le fuseau UTC qui pourrait changer le jour.
      entryDate: DateTime.parse(row['entry_date'] as String),
      createdAt: DateTime.parse(row['created_at'] as String),
    );

/// Une humeur ou un repas fait d'espaces n'est pas renseigné.
String? _filledOrNull(Object? value) {
  final text = (value as String?)?.trim() ?? '';
  return text.isEmpty ? null : text;
}
