import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_care_recipient_repository.dart';

void main() {
  test('lit la ville de la ligne', () {
    final c = careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone', 'city': 'Arras'});

    expect((c.id, c.fullName, c.city), ('proche-1', 'Simone', 'Arras'));
  });

  test('sans ville, ou sans la colonne, la ville est nulle', () {
    expect(careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone', 'city': null}).city, isNull);
    expect(careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone'}).city, isNull);
  });
}
