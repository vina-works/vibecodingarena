import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/data/repositories/supabase_task_repository.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';

Map<String, dynamic> _row({
  String type = 'rdv',
  String? dueAt,
  String? status = 'a_faire',
  Object? amount,
}) =>
    {
      'id': 't-1',
      'care_recipient_id': 'proche-1',
      'title': 'Cardiologue',
      'type': type,
      'due_at': dueAt,
      'status': status,
      'amount': amount,
    };

// Seule la lecture d'une ligne se teste ici : la requête passe par le réseau,
// et la RLS est vérifiée par les tests pgTAP de la base.
void main() {
  test('lit une ligne de public.tasks', () {
    final task = taskFromRow(_row(dueAt: '2026-12-09T13:30:00+00:00'));

    expect([task.id, task.careRecipientId, task.title], ['t-1', 'proche-1', 'Cardiologue']);
    expect(task.type, TaskType.rdv);
    expect(task.dueAt, DateTime.utc(2026, 12, 9, 13, 30));
    expect(task.status, TaskStatus.aFaire);
    expect(task.amount, isNull);
  });

  test('accepte une tâche sans échéance', () {
    expect(taskFromRow(_row(type: 'depense')).dueAt, isNull);
  });

  test('refuse un type inconnu', () {
    expect(() => taskFromRow(_row(type: 'inconnu')), throwsFormatException);
  });

  test('lit chaque statut de la base', () {
    final statuses = [
      for (final s in ['a_faire', 'en_attente', 'pris_en_charge', 'fait'])
        taskFromRow(_row(status: s)).status,
    ];

    expect(statuses, [
      TaskStatus.aFaire,
      TaskStatus.enAttente,
      TaskStatus.prisEnCharge,
      TaskStatus.fait,
    ]);
  });

  test('refuse un statut inconnu ou absent', () {
    expect(() => taskFromRow(_row(status: 'annule')), throwsFormatException);
    expect(() => taskFromRow(_row(status: null)), throwsFormatException);
  });

  test('lit le montant, en nombre entier, décimal ou en texte', () {
    expect(taskFromRow(_row(type: 'depense', amount: 45)).amount, 45.0);
    expect(taskFromRow(_row(type: 'depense', amount: 23.5)).amount, 23.5);
    expect(taskFromRow(_row(type: 'depense', amount: '12.40')).amount, 12.4);
  });

  test('traite NaN comme un montant inconnu, refuse un montant illisible', () {
    expect(taskFromRow(_row(type: 'depense', amount: 'NaN')).amount, isNull);
    expect(() => taskFromRow(_row(type: 'depense', amount: 'douze')), throwsFormatException);
    expect(() => taskFromRow(_row(type: 'depense', amount: true)), throwsFormatException);
  });

  test('lit le responsable, son pseudo et la note', () {
    final task = taskFromRow({
      ..._row(),
      'assigned_to': 'profil-2',
      'note': 'Prendre la carte vitale.',
      'assignee': {'display_name': 'Bob'},
    });

    expect(
      [task.assignedTo, task.assigneeName, task.note],
      ['profil-2', 'Bob', 'Prendre la carte vitale.'],
    );
  });

  test('sans responsable ni note, ou quand la base cache le profil', () {
    final plain = taskFromRow(_row());
    expect([plain.assignedTo, plain.assigneeName, plain.note], [null, null, '']);

    final hidden = taskFromRow({..._row(), 'assigned_to': 'profil-2', 'assignee': null});
    expect([hidden.assignedTo, hidden.assigneeName], ['profil-2', null]);
  });

  test('lit le payeur et son pseudo, ou rien quand il manque ou que la base le cache', () {
    final paid = taskFromRow({..._row(type: 'depense'), 'paid_by': 'profil-mia', 'payer': {'display_name': 'Mia'}});
    expect([paid.paidBy, paid.payerName], ['profil-mia', 'Mia']);

    final plain = taskFromRow(_row(type: 'depense'));
    expect([plain.paidBy, plain.payerName], [null, null]);

    final hidden = taskFromRow({..._row(type: 'depense'), 'paid_by': 'profil-mia', 'payer': null});
    expect([hidden.paidBy, hidden.payerName], ['profil-mia', null]);
  });

  test("lit un payeur possible depuis circle_members, même quand la base cache son pseudo", () {
    expect(payerFromRow({'profile_id': 'profil-mia', 'profiles': {'display_name': 'Mia'}}),
        const Payer(profileId: 'profil-mia', displayName: 'Mia'));
    expect(payerFromRow({'profile_id': 'profil-mia', 'profiles': null}),
        const Payer(profileId: 'profil-mia'));
  });

  test("lit une tâche faite pour l'équité, avec ses dates, ou sans", () {
    final task = doneTaskFromRow({
      'type': 'rdv',
      'amount': null,
      'assigned_to': 'moi',
      'paid_by': null,
      'due_at': '2026-12-02T13:00:00+00:00',
      'ends_at': '2026-12-02T14:30:00+00:00',
      'done_at': '2026-12-02T15:00:00+00:00',
    });
    expect(task.assignedTo, 'moi');
    expect(task.duration, const Duration(minutes: 90));
    expect(task.doneAt, DateTime.utc(2026, 12, 2, 15));

    final expense = doneTaskFromRow(
        {'type': 'depense', 'amount': '12.5', 'paid_by': 'profil-mia', 'done_at': null});
    expect([expense.amount, expense.paidBy, expense.duration, expense.doneAt],
        [12.5, 'profil-mia', null, null]);
    expect(() => doneTaskFromRow({'type': 'inconnu'}), throwsFormatException);
  });

  test("l'ajout n'écrit ni statut, ni responsable, ni source : la base les pose", () {
    expect(
      taskInsertRow(careRecipientId: 'proche-1', title: 'Taxi', type: TaskType.depense,
          dueAt: DateTime.utc(2026, 12, 9, 13, 30).toLocal(), note: 'Aller-retour', amount: 12.5,
          createdBy: 'moi'),
      {'care_recipient_id': 'proche-1', 'title': 'Taxi', 'type': 'depense',
          'due_at': '2026-12-09T13:30:00.000Z', 'note': 'Aller-retour', 'amount': 12.5, 'created_by': 'moi'},
    );
    // Sans échéance ni montant, ces colonnes ne partent pas : la base garde null.
    expect(taskInsertRow(careRecipientId: 'p', title: 't', type: TaskType.rdv, note: '', createdBy: 'm').keys,
        ['care_recipient_id', 'title', 'type', 'note', 'created_by']);
  });

  test('« Fait » sans responsable à poser : une seule écriture, sans assigned_to', () {
    final writes = taskCompletionWrites(note: 'Ok', paidBy: 'profil-mia');
    expect(writes, hasLength(1));
    expect(writes.single.values, {'status': 'fait', 'note': 'Ok', 'paid_by': 'profil-mia'});
    expect(writes.single.onlyUnassigned, isFalse);
  });

  test("« Fait » avec un responsable à poser : assigned_to seulement si la tâche n'en a pas, "
      "puis la tâche passe en fait sans toucher au responsable posé entre-temps", () {
    final writes = taskCompletionWrites(assigneeId: 'moi');
    expect([for (final w in writes) w.values], [
      {'status': 'fait', 'assigned_to': 'moi'},
      {'status': 'fait'},
    ]);
    expect([for (final w in writes) w.onlyUnassigned], [true, false]);
  });
}
