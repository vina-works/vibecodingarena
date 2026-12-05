import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/get_linked_care_recipient.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

void main() {
  test('retourne la personne aidée liée au compte connecté', () async {
    final repo = FakeCareRecipientRepository(
      // Un proche du cercle n'est pas la fiche liée : le use case ne le rend pas.
      careRecipients: const [CareRecipient(id: 'proche-1', fullName: 'Paul')],
    )..linked = const CareRecipient(id: 'proche-2', fullName: 'Jeanne Martin');

    final res = await makeGetLinkedCareRecipient(repository: repo)();

    final linked = res.when(ok: (v) => v, err: (e) => fail('erreur inattendue : ${e.message}'));
    expect(linked?.id, 'proche-2');
    expect(linked?.fullName, 'Jeanne Martin');
  });

  test('retourne null quand aucune fiche n\'est liée au compte', () async {
    final repo = FakeCareRecipientRepository(
      careRecipients: const [CareRecipient(id: 'proche-1', fullName: 'Paul')],
    );

    final res = await makeGetLinkedCareRecipient(repository: repo)();

    expect(res.when(ok: (v) => v, err: (e) => fail('erreur inattendue : ${e.message}')), isNull);
  });

  test('transmet l\'erreur du repository telle quelle', () async {
    const error = AppError(AppErrorCode.unexpected, "Ton accueil n'a pas pu se charger. Réessaie.");
    final repo = FakeCareRecipientRepository()..linkedError = error;

    final res = await makeGetLinkedCareRecipient(repository: repo)();

    expect(res.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e), error);
  });
}
