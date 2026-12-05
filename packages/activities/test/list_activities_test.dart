import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/activity.dart';
import 'package:vca_activities/src/domain/usecases/list_activities.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_activity_repository.dart';

final _now = DateTime.utc(2026, 12, 5, 10);

List<String> _titles(Result<List<Activity>> r) =>
    r.when(ok: (list) => [for (final a in list) a.title], err: (e) => fail('erreur inattendue : $e'));

void main() {
  group('makeListActivities', () {
    test('écarte les activités passées et trie par date, la plus proche en premier', () async {
      final repo = FakeActivityRepository(Result.ok([
        activity('Dans un mois', DateTime.utc(2027, 1, 5)),
        activity('Hier', DateTime.utc(2026, 12, 4, 10)),
        activity('Maintenant', _now),
        activity('Il y a une minute', _now.subtract(const Duration(minutes: 1))),
        activity('Demain', DateTime.utc(2026, 12, 6, 14)),
      ]));

      final res = await makeListActivities(repository: repo, now: () => _now)();

      expect(_titles(res), ['Maintenant', 'Demain', 'Dans un mois']);
      expect(repo.lastFrom, _now);
    });

    test('garde une activité commencée jusqu\'à sa fin, et l\'écarte une fois terminée', () async {
      final repo = FakeActivityRepository(Result.ok([
        activity('Terminée', _now.subtract(const Duration(hours: 2)),
            endsAt: _now.subtract(const Duration(minutes: 1))),
        activity('Demain', DateTime.utc(2026, 12, 6, 14), endsAt: DateTime.utc(2026, 12, 6, 16)),
        activity('Finit maintenant', _now.subtract(const Duration(hours: 1)), endsAt: _now),
        activity('En cours', _now.subtract(const Duration(minutes: 30)),
            endsAt: _now.add(const Duration(hours: 1))),
      ]));

      final res = await makeListActivities(repository: repo, now: () => _now)();

      expect(_titles(res), ['Finit maintenant', 'En cours', 'Demain']);
    });

    test('transmet l\'erreur du repository', () async {
      const error = AppError(AppErrorCode.unexpected, "Les activités n'ont pas pu se charger. Réessaie.");
      final repo = FakeActivityRepository(const Result.err(error));

      final res = await makeListActivities(repository: repo, now: () => _now)();

      expect(res.when(ok: (_) => null, err: (e) => e), same(error));
    });
  });

  group('filterByWord', () {
    final list = [
      activity('Atelier mémoire', _now, theme: 'Santé'),
      activity('Sortie au théâtre', _now, theme: 'Culture'),
      activity('Loto du club', _now, theme: 'Jeux'),
    ];
    List<String> titlesFor(String word) => [for (final a in filterByWord(list, word)) a.title];

    test('garde les activités dont le titre contient le mot, sans tenir compte des majuscules', () {
      expect(titlesFor('LOTO'), ['Loto du club']);
    });

    test('cherche aussi dans le thème', () {
      expect(titlesFor('culture'), ['Sortie au théâtre']);
    });

    test('ne tient pas compte des accents, dans un sens comme dans l\'autre', () {
      expect(titlesFor('theatre'), ['Sortie au théâtre']);
      expect(titlesFor('sante'), ['Atelier mémoire']);
      expect(titlesFor('MÉMOIRE'), ['Atelier mémoire']);
    });

    test('garde les tirets : « mi temps » ne trouve pas « mi-temps »', () {
      final withDash = [activity('Jeu à mi-temps', _now)];
      expect([for (final a in filterByWord(withDash, 'mi temps')) a.title], isEmpty);
      expect([for (final a in filterByWord(withDash, 'MI-TEMPS')) a.title], ['Jeu à mi-temps']);
    });

    test('un mot vide ou fait d\'espaces garde tout', () {
      expect(titlesFor('  '), hasLength(3));
    });

    test('rend une liste vide quand rien ne correspond', () {
      expect(titlesFor('piscine'), isEmpty);
    });
  });
}
