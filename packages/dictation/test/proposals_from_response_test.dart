import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/data/repositories/supabase_item_extractor.dart';
import 'package:vca_dictation/src/domain/entities/proposals.dart';
import 'package:vca_shared/vca_shared.dart';

Proposals _ok(Object? data) =>
    (proposalsFromResponse(data) as Ok<Proposals>).value;
AppError _err(Object? data) =>
    (proposalsFromResponse(data) as Err<Proposals>).error;

// La requête passe par le réseau : seule la lecture de la réponse se teste ici.
void main() {
  test('lit les tâches et les dépenses proposées', () {
    final proposals = _ok({
      'tasks': [
        {
          'title': 'Cardiologue',
          'type': 'rdv',
          'due_at': '2026-12-09T13:30:00Z',
          'note': 'Carte vitale',
        },
        {'title': 'Pain', 'type': 'course'},
      ],
      'expenses': [
        {'title': 'Taxi', 'amount': 23.5, 'date': '2026-12-04'},
        {'title': 'Pharmacie', 'amount': 12},
      ],
    });

    final rdv = proposals.tasks.first;
    expect(
      [rdv.title, rdv.type, rdv.dueAt, rdv.note],
      [
        'Cardiologue',
        ProposedTaskType.rdv,
        DateTime.utc(2026, 12, 9, 13, 30),
        'Carte vitale',
      ],
    );
    expect([proposals.tasks.last.dueAt, proposals.tasks.last.note], [null, '']);
    expect(proposals.expenses.first.amount, 23.5);
    expect(proposals.expenses.first.date, DateTime(2026, 12, 4));
    expect(
      [proposals.expenses.last.amount, proposals.expenses.last.date],
      [12.0, null],
    );
  });

  test('accepte des listes vides', () {
    final proposals = _ok({'tasks': [], 'expenses': []});
    expect([proposals.tasks, proposals.expenses], [isEmpty, isEmpty]);
  });

  test('refuse une réponse qui ne suit pas la forme attendue', () {
    for (final data in <Object?>[
      null,
      'texte',
      {'tasks': []},
      {'expenses': []},
      {'tasks': 'x', 'expenses': []},
      {
        'tasks': ['x'],
        'expenses': [],
      },
      {
        'tasks': [
          {'type': 'rdv'},
        ],
        'expenses': [],
      },
      {
        'tasks': [
          {'title': ' ', 'type': 'rdv'},
        ],
        'expenses': [],
      },
      {
        'tasks': [
          {'title': 'A', 'type': 'rdv', 'due_at': 'demain'},
        ],
        'expenses': [],
      },
      {
        'tasks': [
          {'title': 'A', 'type': 'rdv', 'note': 3},
        ],
        'expenses': [],
      },
      {
        'tasks': [],
        'expenses': [
          {'amount': 3},
        ],
      },
      {
        'tasks': [],
        'expenses': [
          {'title': 'Taxi', 'amount': 3, 'date': 'hier'},
        ],
      },
    ]) {
      expect(_err(data), invalidResponseError, reason: '$data');
    }
  });

  test('refuse un type de tâche inconnu ou absent', () {
    expect(
      _err({
        'tasks': [
          {'title': 'A', 'type': 'loisir'},
        ],
        'expenses': [],
      }),
      invalidResponseError,
    );
    expect(
      _err({
        'tasks': [
          {'title': 'A'},
        ],
        'expenses': [],
      }),
      invalidResponseError,
    );
    expect(
      _err({
        'tasks': [
          {'title': 'A', 'type': 3},
        ],
        'expenses': [],
      }),
      invalidResponseError,
    );
  });

  test('refuse un montant invalide', () {
    for (final amount in <Object?>[
      null,
      '12',
      -1,
      double.nan,
      double.infinity,
    ]) {
      expect(
        _err({
          'tasks': [],
          'expenses': [
            {'title': 'Taxi', 'amount': amount},
          ],
        }),
        invalidResponseError,
        reason: '$amount',
      );
    }
  });
}
