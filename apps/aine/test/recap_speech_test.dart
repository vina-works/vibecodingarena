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
      "Aujourd'hui, rien de nouveau n'a été publié. Repose-toi bien.",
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
      'Voici ta journée. Promenade au jardin. Ton humeur : Contente. '
      'Ton repas : Purée et poulet.',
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
      'Voici ta journée. Atelier musique. Ton humeur : Joyeuse. '
      'Promenade au jardin. Ton repas : Soupe.',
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
      'Voici ta journée. Atelier terminé ! Ton humeur : Calme. '
      'Ton repas : Soupe ?',
    );
  });
}
