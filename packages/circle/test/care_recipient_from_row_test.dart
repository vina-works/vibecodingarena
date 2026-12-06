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

  test('un account_id rempli veut dire que la personne aidée a un compte Aîné', () {
    final linked = careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone', 'account_id': 'compte-1'});
    expect(linked.hasElderAccount, isTrue);
  });

  test("sans account_id, ou sans la colonne, il n'y a pas de compte Aîné", () {
    expect(careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone', 'account_id': null}).hasElderAccount, isFalse);
    expect(careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone'}).hasElderAccount, isFalse);
  });
}
