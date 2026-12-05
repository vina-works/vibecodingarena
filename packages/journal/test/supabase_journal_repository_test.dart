import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/data/repositories/supabase_journal_repository.dart';

Map<String, dynamic> _row({Object? mood, Object? meal, String entryDate = '2026-12-05'}) => {
      'id': 'j-1',
      'care_recipient_id': 'proche-1',
      'content': 'Belle promenade au jardin.',
      'mood': mood,
      'meal': meal,
      'entry_date': entryDate,
      'created_at': '2026-12-05T16:30:00+00:00',
    };

// Seule la lecture d'une ligne se teste ici : la requête passe par le réseau,
// et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test('lit une ligne de public.journal_entries', () {
    final entry = journalEntryFromRow(_row(mood: 'Joyeuse', meal: 'A tout mangé'));

    expect(
      [entry.id, entry.careRecipientId, entry.content, entry.mood, entry.meal],
      ['j-1', 'proche-1', 'Belle promenade au jardin.', 'Joyeuse', 'A tout mangé'],
    );
    expect(entry.createdAt, DateTime.utc(2026, 12, 5, 16, 30));
  });

  test('lit la date du jour sans la décaler de fuseau', () {
    final date = journalEntryFromRow(_row(entryDate: '2026-12-31')).entryDate;

    expect([date.year, date.month, date.day], [2026, 12, 31]);
  });

  test('une humeur ou un repas absent ou vide n\'est pas renseigné', () {
    final absent = journalEntryFromRow(_row());
    final blank = journalEntryFromRow(_row(mood: '  ', meal: ''));

    expect([absent.mood, absent.meal, blank.mood, blank.meal], [null, null, null, null]);
  });

  test('refuse une ligne illisible', () {
    expect(() => journalEntryFromRow({..._row(), 'content': null}), throwsA(anything));
    expect(() => journalEntryFromRow(_row(entryDate: 'hier')), throwsFormatException);
  });
}
