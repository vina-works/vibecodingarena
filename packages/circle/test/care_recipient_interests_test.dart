import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_care_recipient_repository.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/entities/care_recipient_interests.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/update_care_recipient_interests.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

AppError _error<T>(Result<T> r) => r.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);
List<String> _value(Result<List<String>> r) => r.when(ok: (v) => v, err: (e) => fail('erreur inattendue : ${e.message}'));

void main() {
  group('ajouter un centre d\'intérêt', () {
    test('ajoute à la fin, sans espaces autour', () {
      expect(_value(addCareRecipientInterest(['Jeux'], '  Musique  ')), ['Jeux', 'Musique']);
    });

    for (final raw in ['', '   ']) {
      test('refuse un texte vide (« $raw »)', () {
        expect(_error(addCareRecipientInterest([], raw)).message, "Écris un centre d'intérêt.");
      });
    }

    for (final raw in [' - ', "'", '’', '- - -']) {
      test('refuse une saisie faite seulement de séparateurs (« $raw »)', () {
        final error = _error(addCareRecipientInterest([], raw));
        expect(error.code, AppErrorCode.validation);
        expect(error.message, emptyInterestError.message);
      });
    }

    test('normalizeCareRecipientInterests refuse une saisie faite seulement de séparateurs', () {
      final error = _error(normalizeCareRecipientInterests(['Musique', ' - - ']));
      expect(error.code, AppErrorCode.validation);
      expect(error.message, emptyInterestError.message);
    });

    test('garde le comportement d\'un texte valide (« Jardinage »)', () {
      expect(_value(addCareRecipientInterest(['Jeux'], '  Jardinage  ')), ['Jeux', 'Jardinage']);
    });

    test('accepte 60 caractères, refuse 61', () {
      expect(addCareRecipientInterest([], 'a' * 60).isOk, isTrue);
      // Comme Postgres, on compte les caractères, pas les unités UTF-16.
      expect(addCareRecipientInterest([], '${'a' * 59}𝄞').isOk, isTrue);
      expect(_error(addCareRecipientInterest([], 'a' * 61)).message, "Un centre d'intérêt fait 60 caractères au plus.");
    });

    for (final raw in ['Théâtre', 'THEATRE', ' théatre ', 'Thé âtre']) {
      test('refuse « $raw », doublon de « theatre » sans casse, accents ni espaces', () {
        final error = _error(addCareRecipientInterest(['theatre'], raw));
        expect(error.code, AppErrorCode.validation);
        expect(error.message, '« ${raw.trim()} » est déjà dans la liste.');
      });
    }

    // Même clé que les suggestions d'activités (#147) : avant, tirets et apostrophes
    // départageaient deux centres d'intérêt que les suggestions confondaient.
    for (final (current, raw) in [('Jeux-vidéo', 'jeux video'), ("L'atelier", 'L’atelier'), ("L'atelier", 'latelier')]) {
      test('refuse « $raw », doublon de « $current » sans tirets ni apostrophes', () {
        expect(_error(addCareRecipientInterest([current], raw)).message, '« $raw » est déjà dans la liste.');
      });
    }

    test('accepte 20 centres d\'intérêt, refuse le 21e', () {
      final twenty = [for (var i = 1; i <= 20; i++) 'intérêt $i'];
      expect(addCareRecipientInterest(twenty.sublist(1), twenty.first).isOk, isTrue);
      expect(_error(addCareRecipientInterest(twenty, 'Jeux')).message, "Ton proche a 20 centres d'intérêt au plus.");
    });
  });

  group('modifier les centres d\'intérêt', () {
    final simone = CareRecipient(id: 'proche-1', fullName: 'Simone', city: 'Arras');

    test('enregistre la liste nettoyée et garde la ville', () async {
      final repo = FakeCareRecipientRepository(careRecipients: [simone]);

      final res = await makeUpdateCareRecipientInterests(repository: repo)(
          careRecipientId: 'proche-1', interests: [' Jeux ', 'Musique']);

      expect(repo.lastInterests, ['Jeux', 'Musique']);
      final updated = res.when(ok: (c) => c, err: (e) => fail(e.message));
      expect(updated.interests, ['Jeux', 'Musique']);
      expect(updated.city, 'Arras');
    });

    test('une liste vide efface les centres d\'intérêt', () async {
      final repo = FakeCareRecipientRepository(careRecipients: [simone]);

      final res = await makeUpdateCareRecipientInterests(repository: repo)(careRecipientId: 'proche-1', interests: []);

      expect(res.isOk, isTrue);
      expect(repo.lastInterests, isEmpty);
    });

    for (final interests in [
      ['Jeux', 'jeux'],
      ['Jeux', '  '],
      ['a' * 61],
      [for (var i = 1; i <= 21; i++) 'intérêt $i'],
    ]) {
      test('refuse $interests sans appeler le repository', () async {
        final repo = FakeCareRecipientRepository(careRecipients: [simone]);

        final res = await makeUpdateCareRecipientInterests(repository: repo)(
            careRecipientId: 'proche-1', interests: interests);

        expect(_error(res).code, AppErrorCode.validation);
        expect(repo.updateInterestsCalls, 0);
      });
    }

    test('rend l\'erreur du repository', () async {
      const error = AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça.");
      final repo = FakeCareRecipientRepository(careRecipients: [simone], updateInterestsError: error);

      final res = await makeUpdateCareRecipientInterests(repository: repo)(careRecipientId: 'proche-1', interests: ['Jeux']);

      expect(_error(res), error);
    });
  });

  group('centres d\'intérêt à la création', () {
    test('crée le proche avec ses centres d\'intérêt nettoyés', () async {
      final repo = FakeCareRecipientRepository();

      final res = await makeCreateCareRecipient(repository: repo)(fullName: 'Simone', interests: [' Jeux ', 'Musique']);

      expect(res.isOk, isTrue);
      expect(repo.lastInterests, ['Jeux', 'Musique']);
    });

    test('sans centre d\'intérêt, crée le proche avec une liste vide', () async {
      final repo = FakeCareRecipientRepository();

      await makeCreateCareRecipient(repository: repo)(fullName: 'Simone');

      expect(repo.lastInterests, isEmpty);
    });

    test('refuse un doublon sans appeler le repository', () async {
      final repo = FakeCareRecipientRepository();

      final res = await makeCreateCareRecipient(repository: repo)(fullName: 'Simone', interests: ['Jeux', 'JEUX']);

      expect(_error(res).message, '« JEUX » est déjà dans la liste.');
      expect(repo.createCalls, 0);
    });
  });

  group('lecture de la ligne', () {
    test('lit les centres d\'intérêt de la colonne text[]', () {
      final c = careRecipientFromRow({
        'id': 'proche-1',
        'full_name': 'Simone',
        'interests': <dynamic>['Jeux', 'Musique'],
      });

      expect(c.interests, ['Jeux', 'Musique']);
    });

    test('sans la colonne, la liste est vide', () {
      expect(careRecipientFromRow({'id': 'proche-1', 'full_name': 'Simone'}).interests, isEmpty);
    });
  });
}
