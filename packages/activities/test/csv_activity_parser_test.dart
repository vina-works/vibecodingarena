import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/usecases/csv_activity_parser.dart';

void main() {
  test('analyse un CSV point-virgule français avec en-tête et guillemets', () {
    const csv = '''
titre;theme;debut;fin;lieu;places;description;plain_pied;accompagnant
"Thé dansant, spécial";Sortie;13/12/2026 15:00;13/12/2026 17:00;Salle des fêtes;40;Avec orchestre;oui;non
Belote du club;Jeux;2026-12-15 14:00;2026-12-15 16:00;Foyer municipal;16;;non;oui
''';

    final res = parseActivitiesCsv(csv);
    expect(res.errors, isEmpty);
    expect(res.validRows.length, 2);

    expect(res.validRows[0].title, 'Thé dansant, spécial');
    expect(res.validRows[0].capacity, 40);
    expect(res.validRows[0].stepFree, isTrue);
    expect(res.validRows[0].companionWelcome, isFalse);

    expect(res.validRows[1].title, 'Belote du club');
    expect(res.validRows[1].stepFree, isFalse);
    expect(res.validRows[1].companionWelcome, isTrue);
  });

  test('signale les lignes invalides sans bloquer les lignes valides', () {
    const csv = '''
titre,theme,debut,fin,lieu,places
A,Sortie,13/12/2026 15:00,13/12/2026 17:00,Salle des fêtes,40
Atelier chant,Chant,13/12/2026 15:00,13/12/2026 14:00,Mairie,12
Marche douce,Sortie,pas-une-date,13/12/2026 16:00,Parc,15
Atelier mémoire,Jeux,16/12/2026 14h00,16/12/2026 16h00,CCAS Lyon 3e,12
''';

    final res = parseActivitiesCsv(csv);
    expect(res.validRows.length, 1);
    expect(res.validRows.single.title, 'Atelier mémoire');
    expect(res.errors.length, 3);
    expect(res.errors[0].lineNumber, 2);
    expect(res.errors[1].lineNumber, 3);
    expect(res.errors[2].lineNumber, 4);
  });

  test('refuse un contenu CSV vide', () {
    final res = parseActivitiesCsv('   \n  ');
    expect(res.validRows, isEmpty);
    expect(res.errors.length, 1);
  });
}
