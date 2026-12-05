import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/data/repositories/supabase_activity_repository.dart';

// Seule la lecture d'une ligne se teste ici : la requête passe par le réseau,
// et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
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
  });

  test('refuse une ligne sans date', () {
    expect(
      () => activityFromRow({'id': 'a-1', 'title': 'x', 'theme': 'y', 'location': 'z', 'capacity': 1}),
      throwsA(isA<TypeError>()),
    );
  });
}
