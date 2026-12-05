import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/domain/entities/suggestion_criteria.dart';
import 'package:vca_activities/src/domain/repositories/suggestion_criteria_repository.dart';
import 'package:vca_activities/src/domain/usecases/load_suggestion_criteria.dart';
import 'package:vca_activities/src/domain/usecases/suggest_activities.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_activity_repository.dart';

final _day = DateTime.utc(2026, 12, 10, 14);

List<String> _titles(List<Activity> list) => [for (final a in list) a.title];

List<String> _suggest(List<Activity> upcoming, {List<String> interests = const [], String? city}) =>
    _titles(suggestActivities(upcoming, SuggestionCriteria(interests: interests, city: city)));

class _FakeCriteriaRepository implements SuggestionCriteriaRepository {
  _FakeCriteriaRepository(this.result);

  final Result<SuggestionCriteria> result;
  String? lastId;

  @override
  Future<Result<SuggestionCriteria>> suggestionCriteria({required String careRecipientId}) async {
    lastId = careRecipientId;
    return result;
  }
}

void main() {
  group('suggestActivities', () {
    test('suggère une activité dont le thème est un centre d\'intérêt, et rien d\'autre', () {
      final upcoming = [
        activity('Chorale', _day, theme: 'Musique'),
        activity('Loto', _day, theme: 'Jeux'),
      ];

      expect(_suggest(upcoming, interests: ['Musique']), ['Chorale']);
    });

    test('compare le thème sans tenir compte des majuscules', () {
      expect(_suggest([activity('Chorale', _day, theme: 'MUSIQUE')], interests: ['musique']), ['Chorale']);
    });

    test('compare le thème sans tenir compte des accents', () {
      expect(_suggest([activity('Pièce', _day, theme: 'Théâtre')], interests: ['theatre']), ['Pièce']);
    });

    test('compare le thème sans tenir compte des espaces', () {
      expect(_suggest([activity('Cuisine', _day, theme: 'Arts de la table')], interests: ['artsdelatable']),
          ['Cuisine']);
    });

    test('ne suggère pas une activité dont le thème contient seulement l\'intérêt', () {
      expect(_suggest([activity('Concert', _day, theme: 'Musique classique')], interests: ['Musique']), isEmpty);
    });

    test('suggère une activité dont le lieu contient la ville, même comparaison', () {
      final upcoming = [
        activity('Balade', _day, location: 'Parc de Saint-Étienne'),
        activity('Loto', _day, location: 'Salle des fêtes de Lyon'),
      ];

      expect(_suggest(upcoming, city: 'Lyon'), ['Loto']);
      expect(_suggest(upcoming, city: 'SAINT-ÉTIENNE'), ['Balade']);
      expect(_suggest(upcoming, city: 'saint-etienne'), ['Balade']);
    });

    test('compare la ville sans tenir compte des espaces', () {
      final upcoming = [activity('Balade', _day, location: 'Bords de Loire, Le Puy en Velay')];

      expect(_suggest(upcoming, city: 'LePuyenVelay'), ['Balade']);
      expect(_suggest(upcoming, city: 'Le  Puy en  Velay'), ['Balade']);
    });

    test('compare la ville sans tenir compte des tirets', () {
      final upcoming = [activity('Balade', _day, location: 'Parc de Saint-Étienne')];

      expect(_suggest(upcoming, city: 'saint etienne'), ['Balade']);
      expect(_suggest(upcoming, city: 'SaintEtienne'), ['Balade']);
      expect(_suggest([activity('Loto', _day, location: 'Salle de Saint Étienne')], city: 'Saint-Étienne'),
          ['Loto']);
    });

    test('compare la ville sans tenir compte des apostrophes droites ou typographiques', () {
      final upcoming = [
        activity('Balade', _day, location: "Bords de l'Oise, L'Isle-Adam"),
        activity('Atelier', _day.add(const Duration(days: 1)),
            location: 'Salle 2', organizationAddress: '1 rue Haute, 95290 L’Isle-Adam'),
      ];

      expect(_suggest(upcoming, city: 'L Isle Adam'), ['Balade', 'Atelier']);
      expect(_suggest(upcoming, city: 'lisle adam'), ['Balade', 'Atelier']);
      expect(_suggest([activity('Loto', _day, location: 'Salle de L Isle Adam')], city: 'L’Isle-Adam'), ['Loto']);
    });

    test('ignore une ville faite seulement de tirets ou d\'apostrophes', () {
      // Sans ce garde-fou, la ville nettoyée serait vide, donc contenue dans tout lieu.
      expect(_suggest([activity('Loto', _day, location: "Salle -'’ du fond")], city: " - ' ’ "), isEmpty);
    });

    test('compare le thème sans tenir compte des tirets ni des apostrophes', () {
      expect(_suggest([activity('Atelier', _day, theme: 'Bien-être')], interests: ['bien etre']), ['Atelier']);
      expect(_suggest([activity('Visite', _day, theme: "Arts d'aujourd’hui")], interests: ['arts d aujourd hui']),
          ['Visite']);
    });

    test('suggère une activité dont seule l\'adresse de la structure contient la ville', () {
      final upcoming = [
        activity('Atelier', _day, location: 'Salle 2', organizationAddress: '3 rue Haute, 69000 Lyon'),
        activity('Loto', _day, location: 'Salle 3'),
      ];

      expect(_suggest(upcoming, city: 'Lyon'), ['Atelier']);
    });

    test('ignore un intérêt ou une ville faits seulement d\'espaces', () {
      final upcoming = [activity('Loto', _day, theme: 'Jeux', location: 'Salle des fêtes')];

      expect(_suggest(upcoming, interests: ['  ', ''], city: '   '), isEmpty);
    });

    test('met d\'abord les activités qui remplissent les deux critères, puis trie par date', () {
      final upcoming = [
        activity('Thème seul, tôt', DateTime.utc(2026, 12, 6), theme: 'Musique'),
        activity('Les deux, tard', DateTime.utc(2026, 12, 20), theme: 'Musique', location: 'Lyon'),
        activity('Ville seule, plus tôt', DateTime.utc(2026, 12, 5), location: 'Lyon'),
        activity('Les deux, tôt', DateTime.utc(2026, 12, 8), theme: 'Musique', location: 'Lyon'),
        activity('Aucun', DateTime.utc(2026, 12, 1)),
      ];

      expect(_suggest(upcoming, interests: ['Musique'], city: 'Lyon'),
          ['Les deux, tôt', 'Les deux, tard', 'Ville seule, plus tôt', 'Thème seul, tôt']);
    });

    test('ne suggère rien sans intérêt ni ville', () {
      expect(_suggest([activity('Loto', _day)]), isEmpty);
    });
  });

  group('SuggestionCriteria.isEmpty', () {
    test('vrai sans intérêt ni ville, ou avec seulement des blancs', () {
      expect(const SuggestionCriteria(interests: [], city: null).isEmpty, isTrue);
      expect(const SuggestionCriteria(interests: [' '], city: '  ').isEmpty, isTrue);
      expect(const SuggestionCriteria(interests: ['Jeux'], city: null).isEmpty, isFalse);
      expect(const SuggestionCriteria(interests: [], city: 'Lyon').isEmpty, isFalse);
    });
  });

  group('makeLoadSuggestionCriteria', () {
    test('lit les critères de la personne aidée demandée', () async {
      final repo = _FakeCriteriaRepository(const Result.ok(SuggestionCriteria(interests: ['Jeux'], city: 'Lyon')));

      final res = await makeLoadSuggestionCriteria(repository: repo)('proche-1');

      expect(repo.lastId, 'proche-1');
      expect(res.when(ok: (c) => [c.interests, c.city], err: (e) => fail('erreur inattendue : $e')), [
        ['Jeux'],
        'Lyon',
      ]);
    });

    test('rend l\'erreur du repository telle quelle', () async {
      const error = AppError(AppErrorCode.unexpected, 'Raté.');
      final res = await makeLoadSuggestionCriteria(repository: _FakeCriteriaRepository(const Result.err(error)))('p');

      expect(res.when(ok: (_) => null, err: (e) => e), error);
    });
  });
}
