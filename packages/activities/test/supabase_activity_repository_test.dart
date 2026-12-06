import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/data/repositories/supabase_activity_repository.dart';
import 'package:vca_activities/src/data/repositories/supabase_suggestion_criteria_repository.dart';

// Seule la lecture d'une ligne se teste ici : la requête passe par le réseau,
// et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test('lit une activité sans nombre de places (capacity vide)', () {
    final a = activityFromRow({
      'id': 'a-2',
      'title': 'Marché de Noël',
      'theme': 'Sortie et voyage',
      'starts_at': '2026-12-19T08:00:00+00:00',
      'ends_at': null,
      'location': 'Place du marché, Veynes',
      'capacity': null,
    });
    expect(a.capacity, isNull);
  });

  test('lit une ligne de public.activities', () {
    final a = activityFromRow({
      'id': 'a-1',
      'title': 'Atelier mémoire',
      'theme': 'Santé',
      'starts_at': '2026-12-09T13:30:00+00:00',
      'location': 'Maison des associations',
      'capacity': 15,
    });

    expect([a.id, a.title, a.theme, a.location], ['a-1', 'Atelier mémoire', 'Santé', 'Maison des associations']);
    expect(a.startsAt, DateTime.utc(2026, 12, 9, 13, 30));
    expect(a.capacity, 15);
    expect(a.photos, isEmpty);
    expect(a.endsAt, isNull);
  });

  test('lit la fin d\'une ligne', () {
    final a = activityFromRow({
      'id': 'a-1',
      'title': 'Loto',
      'theme': 'Jeux',
      'starts_at': '2026-12-01T13:30:00+00:00',
      'ends_at': '2026-12-01T15:00:00+00:00',
      'location': 'Salle des fêtes',
      'capacity': 30,
    });

    expect(a.endsAt, DateTime.utc(2026, 12, 1, 15));
  });

  test('filtre sur la fin, et sur le début quand la fin manque', () {
    final now = DateTime.utc(2026, 12, 5, 10);
    const at = '2026-12-05T10:00:00.000Z';

    expect(upcomingFilter(now), 'ends_at.gte.$at,and(ends_at.is.null,starts_at.gte.$at)');
    expect(pastFilter(now), 'ends_at.lt.$at,and(ends_at.is.null,starts_at.lt.$at)');
  });

  test('lit l\'adresse de la structure jointe, et null sans jointure', () {
    Map<String, dynamic> row(Object? organizations) => {
          'id': 'a-1',
          'title': 'Loto',
          'theme': 'Jeux',
          'starts_at': '2026-12-01T13:30:00+00:00',
          'location': 'Salle des fêtes',
          'capacity': 30,
          'organizations': organizations,
        };

    expect(activityFromRow(row({'address': '3 rue Haute, Lyon'})).organizationAddress, '3 rue Haute, Lyon');
    expect(activityFromRow(row(null)).organizationAddress, isNull);
    expect(activityFromRow(row({'address': '3 rue Haute, Lyon'})..remove('organizations')).organizationAddress,
        isNull);
  });

  test('demande l\'adresse de la structure avec les activités à venir', () {
    expect(upcomingColumns, contains('organizations(address)'));
  });

  test('lit les critères d\'une ligne de public.care_recipients', () {
    final full = suggestionCriteriaFromRow({
      'interests': ['Jeux', 'Musique'],
      'city': 'Lyon',
    });
    final empty = suggestionCriteriaFromRow({'interests': <dynamic>[], 'city': null});

    expect([full.interests, full.city], [
      ['Jeux', 'Musique'],
      'Lyon',
    ]);
    expect([empty.interests, empty.city], [isEmpty, isNull]);
  });

  test('lit les photos d\'une ligne', () {
    final a = activityFromRow({
      'id': 'a-1',
      'title': 'Loto',
      'theme': 'Jeux',
      'starts_at': '2026-12-01T13:30:00+00:00',
      'location': 'Salle des fêtes',
      'capacity': 30,
      'photos': ['https://example.test/1.jpg', 'https://example.test/2.jpg'],
    });

    expect(a.photos, ['https://example.test/1.jpg', 'https://example.test/2.jpg']);
  });
}
