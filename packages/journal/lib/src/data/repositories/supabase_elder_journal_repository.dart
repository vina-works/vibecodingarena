import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/elder_journal.dart';
import '../../domain/repositories/elder_journal_repository.dart';
import 'supabase_journal_repository.dart';

const _forbiddenElderJournal = AppError(
  AppErrorCode.forbidden,
  "Tu n'as pas accès aux nouvelles de cet établissement.",
);

const _unexpectedElderJournal = AppError(
  AppErrorCode.unexpected,
  "Les nouvelles n'ont pas pu se charger. Réessaie.",
);

/// Implémentation Supabase de la lecture des nouvelles pour le compte Aîné lié.
class SupabaseElderJournalRepository implements ElderJournalRepository {
  SupabaseElderJournalRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<ElderJournal>> loadElderJournal({
    required String careRecipientId,
  }) async {
    try {
      final careRecipientRow = await _client
          .from('care_recipients')
          .select('ehpad_id')
          .eq('id', careRecipientId)
          .maybeSingle();

      if (careRecipientRow == null) {
        return const Result.err(_forbiddenElderJournal);
      }

      final ehpadId = careRecipientRow['ehpad_id'] as String?;
      if (ehpadId == null) {
        return const Result.ok(
          ElderJournal(organizationName: null, entries: []),
        );
      }

      final orgRow = await _client
          .from('organizations')
          .select('name')
          .eq('id', ehpadId)
          .maybeSingle();
      final organizationName = orgRow?['name'] as String?;

      final rows = await _client
          .from('journal_entries')
          .select(
            'id, care_recipient_id, title, content, mood, meal, entry_date, created_at',
          )
          .eq('care_recipient_id', careRecipientId)
          .eq('ehpad_id', ehpadId)
          .order('entry_date', ascending: false)
          .order('created_at', ascending: false);

      return Result.ok(
        elderJournalFromRows(
          organizationName: organizationName,
          rows: List<Map<String, dynamic>>.from(rows),
        ),
      );
    } on PostgrestException catch (e) {
      return Result.err(
        e.code == '42501' ? _forbiddenElderJournal : _unexpectedElderJournal,
      );
    } catch (_) {
      return const Result.err(_unexpectedElderJournal);
    }
  }
}

/// Transforme les lignes brutes de Supabase en [ElderJournal].
/// Fonction pure exposée pour les tests.
ElderJournal elderJournalFromRows({
  String? organizationName,
  required List<Map<String, dynamic>> rows,
}) => ElderJournal(
  organizationName: organizationName,
  entries: [for (final row in rows) journalEntryFromRow(row)],
);
