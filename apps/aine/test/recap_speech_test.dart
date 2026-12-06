import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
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

AgendaEntry _agenda(
  String title,
  DateTime startsAt, {
  String? location,
  bool isVisit = false,
}) => AgendaEntry(
  registrationId: 'inscription-$title',
  title: title,
  startsAt: startsAt,
  endsAt: startsAt.add(const Duration(hours: 1)),
  location: location,
  isVisit: isVisit,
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
  test("une visite prévue aujourd'hui est lue même sans nouvelle publiée", () {
    final speech = buildRecapSpeech(
      _recap(const []),
      agenda: [
        _agenda(
          'Visite de Marie',
          DateTime(2026, 12, 6, 15, 30),
          isVisit: true,
        ),
      ],
    );

    expect(speech, 'Voici votre journée. Visite de Marie, à 15 heures 30.');
  });

  test(
    "l'agenda est lu avant les nouvelles, avec le lieu quand il y en a un",
    () {
      final speech = buildRecapSpeech(
        _recap([_entry('entree-1', 'Promenade au jardin')]),
        agenda: [
          _agenda(
            'Atelier poterie',
            DateTime(2026, 12, 6, 14),
            location: 'Salle des fêtes',
          ),
          _agenda(
            'Visite de Marie',
            DateTime(2026, 12, 6, 16, 5),
            isVisit: true,
          ),
        ],
      );

      expect(
        speech,
        'Voici votre journée. Atelier poterie, à 14 heures, Salle des fêtes. '
        'Visite de Marie, à 16 heures 05. Promenade au jardin.',
      );
    },
  );

  test("sans agenda ni nouvelle, on annonce qu'il n'y a rien de nouveau", () {
    expect(
      buildRecapSpeech(_recap(const []), agenda: const []),
      "Aujourd'hui, rien de nouveau n'a été publié. Reposez-vous bien.",
    );
  });
  test('une heure pile se dit « 1 heure », sans s', () {
    final speech = buildRecapSpeech(
      _recap(const []),
      agenda: [_agenda('Visite de Marie', DateTime(2026, 12, 6, 1), isVisit: true)],
    );

    expect(speech, 'Voici votre journée. Visite de Marie, à 1 heure.');
  });

  test("la ponctuation finale d'un titre ne double pas celle de la phrase", () {
    final speech = buildRecapSpeech(
      _recap(const []),
      agenda: [_agenda('Loto !', DateTime(2026, 12, 6, 15))],
    );

    expect(speech, 'Voici votre journée. Loto, à 15 heures.');
  });
}
