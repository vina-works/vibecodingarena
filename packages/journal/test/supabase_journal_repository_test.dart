import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/data/repositories/supabase_elder_journal_repository.dart';
import 'package:vca_journal/src/data/repositories/supabase_journal_repository.dart';

Map<String, dynamic> _row({
  Object? mood,
  Object? meal,
  String entryDate = '2026-12-31',
}) => {
  'id': 'j-1',
  'care_recipient_id': 'proche-1',
  'content': 'Promenade au jardin.',
  'mood': mood,
  'meal': meal,
  'entry_date': entryDate,
  'created_at': '2026-12-31T23:30:00+00:00',
};

// Seule la lecture d'une ligne se teste ici : la requête passe par le réseau,
// et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test(
    'lit une ligne de public.journal_entries, le jour sans décalage de fuseau',
    () {
      final e = journalEntryFromRow(
        _row(mood: 'Joyeuse', meal: 'A tout mangé'),
      );

      expect(
        [e.id, e.careRecipientId, e.content, e.mood, e.meal],
        ['j-1', 'proche-1', 'Promenade au jardin.', 'Joyeuse', 'A tout mangé'],
      );
      expect(
        [e.entryDate.year, e.entryDate.month, e.entryDate.day],
        [2026, 12, 31],
      );
      expect(e.createdAt, DateTime.utc(2026, 12, 31, 23, 30));
      expect(
        () => journalEntryFromRow(_row(entryDate: 'hier')),
        throwsFormatException,
      );
    },
  );

  test('une humeur ou un repas absent ou vide n\'est pas renseigné', () {
    final absent = journalEntryFromRow(_row());
    final blank = journalEntryFromRow(_row(mood: '  ', meal: ''));
    expect(
      [absent.mood, absent.meal, blank.mood, blank.meal],
      [null, null, null, null],
    );
  });

  test(
    'elderJournalFromRows construit l\'entité avec son établissement et ses entrées',
    () {
      final rows = [_row(), _row(mood: 'Joyeuse')];
      final journal = elderJournalFromRows(
        organizationName: 'EHPAD des Tilleuls',
        rows: rows,
      );

      expect(journal.organizationName, 'EHPAD des Tilleuls');
      expect(journal.entries.length, 2);
      expect(journal.entries[1].mood, 'Joyeuse');

      final empty = elderJournalFromRows(organizationName: null, rows: []);
      expect(empty.organizationName, isNull);
      expect(empty.entries, isEmpty);
    },
  );
}
