import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_care_recipient_repository.dart';

// Seule la lecture d'une ligne se teste ici : les requêtes passent par le réseau,
// et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test('lit une ligne de public.care_recipients', () {
    final careRecipient = careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone'});

    expect([careRecipient.id, careRecipient.fullName], ['proche-1', 'Simone']);
  });
}
