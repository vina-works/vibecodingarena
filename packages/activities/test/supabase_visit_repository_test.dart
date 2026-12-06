import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_visit_repository.dart';
import 'package:vca_shared/vca_shared.dart';

// La fonction `propose_visit` passe par le réseau : on teste ici la traduction
// des erreurs. Ses règles sont vérifiées par les tests pgTAP de la base.
void main() {
  test('le refus de la base devient une interdiction en phrase', () {
    final e = proposeVisitErrorFrom(
      const PostgrestException(message: 'forbidden', code: '42501'),
    );

    expect(e.code, AppErrorCode.forbidden);
    expect(
      e.message,
      "Tu ne peux pas proposer de visite à ce proche : tu n'es pas dans son cercle.",
    );
  });

  test('une règle de la base est rendue dans sa phrase', () {
    final e = proposeVisitErrorFrom(
      const PostgrestException(
        message: 'La visite doit commencer plus tard.',
        code: '22023',
      ),
    );

    expect(e.code, AppErrorCode.validation);
    expect(e.message, 'La visite doit commencer plus tard.');
  });

  test('toute autre erreur devient une phrase générique, jamais une trace', () {
    for (final error in [
      const PostgrestException(message: 'boom', code: '23503'),
      Exception('réseau'),
    ]) {
      final e = proposeVisitErrorFrom(error);
      expect(e.code, AppErrorCode.unexpected);
      expect(e.message, "La proposition n'a pas pu partir. Réessaie.");
    }
  });
}
