import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/ehpad_resident.dart';
import '../../domain/entities/journal_entry.dart';
import '../../domain/repositories/journal_repository.dart';

class SupabaseJournalRepository implements JournalRepository {
  SupabaseJournalRepository(this._client);

  final SupabaseClient _client;

  /// La RLS (`journal_entries_select`) ne laisse passer que les entrées d'un
  /// proche dont l'utilisateur est membre du cercle, ou de son EHPAD : le filtre
  /// ci-dessous choisit la personne aidée, il ne protège rien.
  @override
  Future<Result<List<JournalEntry>>> listJournalEntries({
    required String careRecipientId,
  }) async {
    try {
      final rows = await _client
          .from('journal_entries')
          .select(
            'id, care_recipient_id, content, mood, meal, entry_date, created_at',
          )
          .eq('care_recipient_id', careRecipientId)
          .order('entry_date', ascending: false)
          .order('created_at', ascending: false);
      return Result.ok([for (final row in rows) journalEntryFromRow(row)]);
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbidden : _unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  @override
  Future<Result<List<EhpadResident>>> listEhpadResidents({
    required String ehpadId,
  }) async {
    try {
      final rows = await _client
          .from('care_recipients')
          .select('id, full_name, photo_path')
          .eq('ehpad_id', ehpadId)
          .order('full_name', ascending: true);
      final residents = <EhpadResident>[];
      for (final row in rows) {
        final photoPath = row['photo_path'] as String?;
        final photoUrl = await _signProfilePhoto(photoPath);
        residents.add(
          EhpadResident(
            id: row['id'] as String,
            fullName: row['full_name'] as String,
            photoPath: photoPath,
            photoUrl: photoUrl,
          ),
        );
      }
      return Result.ok(residents);
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbidden : _unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  Future<String?> _signProfilePhoto(String? path) async {
    final clean = path?.trim() ?? '';
    if (clean.isEmpty) return null;
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    try {
      return await _client.storage
          .from('profile-photos')
          .createSignedUrl(clean, 3600);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Result<JournalEntry>> createJournalEntry({
    required String ehpadId,
    required String careRecipientId,
    required String content,
    String? mood,
    String? meal,
    required DateTime entryDate,
  }) async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        return const Result.err(
          AppError(
            AppErrorCode.unauthenticated,
            'Connecte-toi pour publier une nouvelle.',
          ),
        );
      }

      final dateStr =
          '${entryDate.year.toString().padLeft(4, '0')}-'
          '${entryDate.month.toString().padLeft(2, '0')}-'
          '${entryDate.day.toString().padLeft(2, '0')}';

      final row = await _client
          .from('journal_entries')
          .insert({
            'ehpad_id': ehpadId,
            'care_recipient_id': careRecipientId,
            'author_id': user.id,
            'content': content,
            'mood': mood,
            'meal': meal,
            'entry_date': dateStr,
          })
          .select(
            'id, care_recipient_id, content, mood, meal, entry_date, created_at',
          )
          .single();

      return Result.ok(journalEntryFromRow(row));
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbidden : _unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }
}

const _forbidden = AppError(
  AppErrorCode.forbidden,
  "Tu n'as pas accès à ce journal.",
);
const _unexpected = AppError(
  AppErrorCode.unexpected,
  "Le journal n'a pas pu se charger. Réessaie.",
);

/// Lit une ligne de `public.journal_entries`. Une ligne illisible lève une exception,
/// que [SupabaseJournalRepository.listJournalEntries] change en erreur.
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
