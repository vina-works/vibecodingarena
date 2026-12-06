import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/data/repositories/supabase_task_repository.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';

/// Faux client HTTP : rend les réponses dans l'ordre et garde les requêtes.
/// Le client Supabase ne touche jamais le réseau.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object)> responses;
  final requests = <({Uri url, String body})>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add((url: request.url, body: await request.finalize().bytesToString()));
    final (status, body) = responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

Map<String, Object?> _row({String? assignedTo}) => {
      'id': 't-1',
      'care_recipient_id': 'proche-1',
      'title': 'Cardiologue',
      'type': 'rdv',
      'due_at': null,
      'status': 'fait',
      'amount': null,
      'assigned_to': assignedTo,
      'note': '',
      'paid_by': null,
    };

void main() {
  late _FakeHttp http_;
  SupabaseTaskRepository repository(List<(int, Object)> responses) {
    http_ = _FakeHttp(responses);
    final client = SupabaseClient('https://example.test', 'cle-publishable-de-test', httpClient: http_);
    addTearDown(client.dispose);
    return SupabaseTaskRepository(client);
  }

  Object? outcome(Result<Task> res) => res.when(ok: (t) => t.assignedTo, err: (e) => (e.code, e.message));
  Map<String, dynamic> body(int i) => jsonDecode(http_.requests[i].body) as Map<String, dynamic>;
  String filters(int i) => Uri.decodeQueryComponent(http_.requests[i].url.query);

  test("« Fait » pose le responsable en une écriture quand la tâche n'en a pas", () async {
    final res = await repository([(200, [_row(assignedTo: 'moi')])])
        .completeTask(taskId: 't-1', assigneeId: 'moi');

    expect(outcome(res), 'moi');
    expect(http_.requests, hasLength(1));
    expect(body(0), {'status': 'fait', 'assigned_to': 'moi'});
    expect(filters(0), allOf(contains('assigned_to=is.null'), contains('status=neq.fait')));
  });

  test("isPrincipal ne compte pas un principal dont l'invitation n'est pas acceptée", () async {
    final res = await repository([(200, [{'profile_id': 'moi'}])])
        .isPrincipal(careRecipientId: 'proche-1', profileId: 'moi');

    expect(res.when(ok: (v) => v, err: (e) => e), isTrue);
    expect(filters(0), allOf(contains('role=eq.principal'), contains('joined_at=not.is.null')));
  });

  test("« Fait » garde le responsable posé entre-temps et passe quand même la tâche en fait",
      () async {
    final res = await repository([(200, <Object>[]), (200, [_row(assignedTo: 'profil-mia')])])
        .completeTask(taskId: 't-1', assigneeId: 'moi');

    expect(outcome(res), 'profil-mia');
    expect(http_.requests, hasLength(2));
    expect(body(1), {'status': 'fait'});
    expect(filters(1), isNot(contains('assigned_to=is.null')));
  });

  test('« Fait » sur une tâche déjà faite ou cachée rend un conflit en phrase', () async {
    final res = await repository([(200, <Object>[]), (200, <Object>[])])
        .completeTask(taskId: 't-1', assigneeId: 'moi');

    expect(outcome(res),
        (AppErrorCode.conflict, "Cette tâche est déjà faite, ou tu n'y as plus accès."));
    expect(http_.requests, hasLength(2));
  });

  test("« Je m'en occupe » ne réessaie pas : une tâche déjà prise rend un conflit", () async {
    final res = await repository([(200, <Object>[])]).takeTask(taskId: 't-1', assigneeId: 'moi');

    expect(outcome(res), (AppErrorCode.conflict, "Quelqu'un vient de la prendre."));
    expect(http_.requests, hasLength(1));
    expect(filters(0), contains('assigned_to=is.null'));
  });

  test('un payeur refusé par la base dès la première écriture rend le message du payeur', () async {
    final res = await repository([
      (400, {
        'code': '23514',
        'message': 'payer must be a member of the circle',
        'details': null,
        'hint': null,
      }),
    ]).completeTask(taskId: 't-1', paidBy: 'profil-x', assigneeId: 'moi');

    expect(outcome(res), (AppErrorCode.validation,
        "Cette personne ne fait plus partie du cercle. Choisis quelqu'un d'autre."));
    expect(http_.requests, hasLength(1));
  });

  test("un refus de tasks_paid_by_expense_only ne parle pas d'un payeur hors du cercle",
      () async {
    final res = await repository([
      (400, {
        'code': '23514',
        'message': 'new row for relation "tasks" violates check constraint '
            '"tasks_paid_by_expense_only"',
        'details': null,
        'hint': null,
      }),
    ]).completeTask(taskId: 't-1', paidBy: 'profil-x');

    expect(outcome(res),
        (AppErrorCode.conflict, "Cette tâche n'est plus une dépense : elle ne peut pas avoir de payeur."));
  });

  test("un autre refus 23514 rend l'erreur générale, sans supposer le payeur", () async {
    final res = await repository([
      (400, {'code': '23514', 'message': 'autre contrainte', 'details': null, 'hint': null}),
    ]).completeTask(taskId: 't-1', paidBy: 'profil-x');

    expect(outcome(res),
        (AppErrorCode.unexpected, "La tâche n'a pas pu être enregistrée. Réessaie."));
  });

  test("les payeurs viennent dans l'ordre d'arrivée dans le cercle, du premier au dernier",
      () async {
    await repository([(200, <Object>[])]).listPayers(careRecipientId: 'proche-1');

    expect(filters(0), contains('order=joined_at.asc.nullslast,profile_id.asc.nullslast'));
  });

  test("l'équité ne lit que les tâches faites de la période, sur done_at", () async {
    final from = DateTime.utc(2026, 12), to = DateTime.utc(2027);
    final res = await repository([
      (200, [{'type': 'rdv', 'assigned_to': 'moi', 'done_at': '2026-12-02T15:00:00+00:00'}]),
    ]).listDoneTasks(careRecipientId: 'proche-1', from: from, to: to);

    expect(res.when(ok: (t) => t.single.assignedTo, err: (e) => e), 'moi');
    expect(filters(0), allOf(contains('status=eq.fait'), contains('done_at=gte.2026-12-01'),
        contains('done_at=lt.2027-01-01'), contains('ends_at')));
  });
}
