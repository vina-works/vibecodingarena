import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/usecases/propose_visit.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_visit_repository.dart';

final _now = DateTime(2026, 12, 5, 10);
final _starts = DateTime(2026, 12, 8, 15);
final _ends = DateTime(2026, 12, 8, 16);

AppError? _error(Result<void> r) => r.when(ok: (_) => null, err: (e) => e);

ProposeVisit _use(FakeVisitRepository repo) =>
    makeProposeVisit(repository: repo, now: () => _now);

void main() {
  test(
    'propose la visite à la personne aidée, lieu et message rognés',
    () async {
      final repo = FakeVisitRepository();

      final res = await _use(repo)(
        careRecipientId: 'proche-1',
        startsAt: _starts,
        endsAt: _ends,
        message: '  Je viens avec des gâteaux.  ',
        location: '  Chez toi  ',
      );

      expect(res.isOk, isTrue);
      expect(repo.proposed, hasLength(1));
      expect(repo.proposed.single.careRecipientId, 'proche-1');
      expect(repo.proposed.single.message, 'Je viens avec des gâteaux.');
      expect(repo.proposed.single.location, 'Chez toi');
    },
  );

  test('un lieu vide ou d\'espaces devient « pas de lieu »', () async {
    final repo = FakeVisitRepository();
    final propose = _use(repo);

    await propose(
      careRecipientId: 'proche-1',
      startsAt: _starts,
      endsAt: _ends,
      location: '   ',
    );
    await propose(
      careRecipientId: 'proche-1',
      startsAt: _starts,
      endsAt: _ends,
    );

    expect(repo.proposed.map((v) => v.location), [null, null]);
    expect(repo.proposed.map((v) => v.message), ['', '']);
  });

  test('demande de choisir un proche sans appeler la base', () async {
    final repo = FakeVisitRepository();

    final res = await _use(repo)(
      careRecipientId: '',
      startsAt: _starts,
      endsAt: _ends,
    );

    expect(_error(res)?.code, AppErrorCode.validation);
    expect(
      _error(res)?.message,
      "Choisis d'abord ton proche dans l'onglet Cercle.",
    );
    expect(repo.proposed, isEmpty);
  });

  test('refuse une visite qui commence dans le passé ou maintenant', () async {
    final repo = FakeVisitRepository();
    final propose = _use(repo);

    for (final start in [_now, _now.subtract(const Duration(hours: 1))]) {
      final res = await propose(
        careRecipientId: 'proche-1',
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
      );
      expect(_error(res)?.message, 'La visite doit commencer plus tard.');
    }
    expect(repo.proposed, isEmpty);
  });

  test(
    'refuse une visite qui finit avant ou en même temps qu\'elle commence',
    () async {
      final repo = FakeVisitRepository();
      final propose = _use(repo);

      for (final end in [
        _starts,
        _starts.subtract(const Duration(minutes: 30)),
      ]) {
        final res = await propose(
          careRecipientId: 'proche-1',
          startsAt: _starts,
          endsAt: end,
        );
        expect(_error(res)?.message, 'La visite doit finir après son début.');
      }
      expect(repo.proposed, isEmpty);
    },
  );

  test('refuse un message de plus de 500 caractères, accepte 500', () async {
    final repo = FakeVisitRepository();
    final propose = _use(repo);

    final tooLong = await propose(
      careRecipientId: 'proche-1',
      startsAt: _starts,
      endsAt: _ends,
      message: 'a' * 501,
    );
    final limit = await propose(
      careRecipientId: 'proche-1',
      startsAt: _starts,
      endsAt: _ends,
      message: 'a' * 500,
    );

    expect(
      _error(tooLong)?.message,
      'Le message de la visite fait 500 caractères au plus.',
    );
    expect(limit.isOk, isTrue);
    expect(repo.proposed, hasLength(1));
  });

  test('compte les caractères comme la base : un emoji vaut un', () async {
    final repo = FakeVisitRepository();

    final res = await _use(repo)(
      careRecipientId: 'proche-1',
      startsAt: _starts,
      endsAt: _ends,
      message: '😀' * 300,
    );

    expect(res.isOk, isTrue);
    expect(repo.proposed, hasLength(1));
  });

  test('refuse un lieu de 1 ou de plus de 200 caractères', () async {
    final repo = FakeVisitRepository();
    final propose = _use(repo);

    for (final place in ['a', 'a' * 201]) {
      final res = await propose(
        careRecipientId: 'proche-1',
        startsAt: _starts,
        endsAt: _ends,
        location: place,
      );
      expect(_error(res)?.message, 'Le lieu fait de 2 à 200 caractères.');
    }
    final limit = await propose(
      careRecipientId: 'proche-1',
      startsAt: _starts,
      endsAt: _ends,
      location: 'a' * 200,
    );
    expect(limit.isOk, isTrue);
    expect(repo.proposed, hasLength(1));
  });

  test('rend l\'erreur du repository telle quelle', () async {
    const failure = AppError(AppErrorCode.forbidden, 'Non.');
    final repo = FakeVisitRepository(failure: failure);

    final res = await _use(repo)(
      careRecipientId: 'proche-1',
      startsAt: _starts,
      endsAt: _ends,
    );

    expect(_error(res), failure);
  });
}
