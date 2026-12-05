import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_registration_repository.dart';
import 'package:vca_shared/vca_shared.dart';

// L'insert passe par le réseau : on teste ici la traduction des erreurs.
// La RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test('la violation d\'unicité devient le message de doublon', () {
    final e = proposeErrorFrom(const PostgrestException(message: 'duplicate key value', code: '23505'));

    expect(e.code, AppErrorCode.conflict);
    expect(e.message, 'Tu as déjà proposé cette activité à ton proche.');
  });

  test('le refus de la RLS devient une interdiction en phrase', () {
    final e = proposeErrorFrom(const PostgrestException(message: 'row-level security', code: '42501'));

    expect(e.code, AppErrorCode.forbidden);
    expect(e.message, "Tu ne peux pas proposer d'activité à ce proche : tu n'es pas dans son cercle.");
  });

  test('toute autre erreur devient une phrase générique, jamais une trace', () {
    for (final error in [const PostgrestException(message: 'foreign key', code: '23503'), Exception('réseau')]) {
      final e = proposeErrorFrom(error);
      expect(e.code, AppErrorCode.unexpected);
      expect(e.message, "La proposition n'a pas pu partir. Réessaie.");
    }
  });

  test('refuse de proposer sans profil connecté, sans appeler la base', () async {
    final client = SupabaseClient('https://example.test', 'cle-publishable-de-test');
    addTearDown(client.dispose);

    final res = await SupabaseRegistrationRepository(client)
        .proposeActivity(activityId: 'a-1', careRecipientId: 'proche-1');

    expect(res.when(ok: (_) => null, err: (e) => e.code), AppErrorCode.unauthenticated);
  });
}
