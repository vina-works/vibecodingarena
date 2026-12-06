import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/usecases/ocr_activity_parser.dart';

void main() {
  test('extrait titre, date, créneau, lieu, places, thème et description d\'une affiche structurée',
      () {
    const raw = '''
Atelier peinture et aquarelle
Le 18/12/2026 de 14h30 à 16h30
Lieu : Salle des Tilleuls, 12 rue Pasteur
20 places disponibles
Matériel fourni, goûter offert aux participants.
''';

    final draft = parseActivityFromOcrText(raw);

    expect(draft.title, 'Atelier peinture et aquarelle');
    expect(draft.startsAt, DateTime(2026, 12, 18, 14, 30));
    expect(draft.endsAt, DateTime(2026, 12, 18, 16, 30));
    expect(draft.location, 'Salle des Tilleuls, 12 rue Pasteur');
    expect(draft.capacity, 20);
    expect(draft.theme, 'Atelier créatif');
    expect(draft.description, contains('Matériel fourni'));
  });

  test('gère un horaire unique sans heure de fin et les thèmes par mots-clés',
      () {
    const raw = '''
Chorale du CCAS de printemps
22/12/2026 15h00
Foyer municipal Jean Jaurès
''';

    final draft = parseActivityFromOcrText(raw);

    expect(draft.title, 'Chorale du CCAS de printemps');
    expect(draft.theme, 'Chant');
    expect(draft.startsAt, DateTime(2026, 12, 22, 15, 0));
    expect(draft.endsAt, DateTime(2026, 12, 22, 17, 0));
    expect(draft.location, 'Foyer municipal Jean Jaurès');
  });

  test('retourne une ébauche sûre sur texte minimal ou vide', () {
    final empty = parseActivityFromOcrText('   \n  ');
    expect(empty.title, '');
    expect(empty.description, '');
    expect(empty.startsAt, isNull);
    expect(empty.location, '');
  });
}
