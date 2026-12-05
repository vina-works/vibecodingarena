import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_care_recipient_repository.dart';

// Les colonnes écrites dans public.care_recipients : une faute de frappe y
// passerait sinon la CI, la requête partant au réseau (#147).
void main() {
  test('la création écrit full_name, created_by, city et interests', () {
    expect(
      careRecipientInsertRow(fullName: 'Simone', createdBy: 'u-1', city: 'Arras', interests: ['Jeux']),
      {
        'full_name': 'Simone',
        'created_by': 'u-1',
        'city': 'Arras',
        'interests': ['Jeux'],
      },
    );
  });

  test('la création sans ville n\'écrit pas city', () {
    expect(
      careRecipientInsertRow(fullName: 'Simone', createdBy: 'u-1', city: null, interests: const []),
      {'full_name': 'Simone', 'created_by': 'u-1', 'interests': <String>[]},
    );
  });

  test('modifier la ville écrit city, même effacée', () {
    expect(careRecipientCityUpdate('Lyon'), {'city': 'Lyon'});
    expect(careRecipientCityUpdate(null), {'city': null});
  });

  test('modifier les centres d\'intérêt écrit interests', () {
    expect(careRecipientInterestsUpdate(['Jeux', 'Musique']), {
      'interests': ['Jeux', 'Musique'],
    });
  });
}
