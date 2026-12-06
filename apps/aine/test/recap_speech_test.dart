import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/recap_speech.dart';
import 'package:vca_journal/vca_journal.dart';

JournalEntry _entry(String id, String content, {String? mood, String? meal}) =>
    JournalEntry(
      id: id,
      careRecipientId: 'proche-1',
      content: content,
      mood: mood,
      meal: meal,
      entryDate: DateTime(2026, 12, 6),
      createdAt: DateTime(2026, 12, 6, 12),
    );

DailyRecap _recap(List<JournalEntry> entries) => DailyRecap(
  careRecipientId: 'proche-1',
  day: DateTime(2026, 12, 6),
  entries: entries,
);

void main() {
  test("un récap vide annonce qu'il n'y a rien de nouveau", () {
    expect(
      buildRecapSpeech(_recap(const [])),
      "Aujourd'hui, rien de nouveau n'a été publié. Reposez-vous bien.",
    );
  });

  test('une entrée prononce son contenu, son humeur et son repas', () {
    final speech = buildRecapSpeech(
      _recap([
        _entry(
          'entree-1',
          'Promenade au jardin',
          mood: 'Contente',
          meal: 'Purée et poulet',
        ),
      ]),
    );

    expect(
      speech,
      'Voici votre journée. Promenade au jardin. Votre humeur : Contente. '
      'Votre repas : Purée et poulet.',
    );
  });

  test("plusieurs entrées gardent l'ordre du récap", () {
    final speech = buildRecapSpeech(
      _recap([
        _entry('entree-2', 'Atelier musique', mood: 'Joyeuse'),
        _entry('entree-1', 'Promenade au jardin', meal: 'Soupe'),
      ]),
    );

    expect(
      speech,
      'Voici votre journée. Atelier musique. Votre humeur : Joyeuse. '
      'Promenade au jardin. Votre repas : Soupe.',
    );
  });

  test('une phrase déjà ponctuée ne reçoit pas de second point', () {
    final speech = buildRecapSpeech(
      _recap([
        _entry(
          'entree-1',
          'Atelier terminé !',
          mood: 'Calme.',
          meal: 'Soupe ?',
        ),
      ]),
    );

    expect(
      speech,
      'Voici votre journée. Atelier terminé ! Votre humeur : Calme. '
      'Votre repas : Soupe ?',
    );
  });
}
