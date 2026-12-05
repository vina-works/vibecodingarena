import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

Widget _app(ListTasks listTasks, {String? careRecipientId = 'proche-1'}) => MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: careRecipientId,
          listTasks: listTasks,
          listTasksOfType: _noExpenses,
        ),
      ),
    );

// Ces tests restent sur la vue Planning : la vue Dépenses a ses propres tests.
Future<Result<List<Task>>> _noExpenses({required String careRecipientId, required TaskType type}) =>
    fail('la vue Dépenses ne doit pas se charger');

ListTasks _listing(Result<List<Task>> result) =>
    makeListTasks(repository: FakeTaskRepository(result));

Task _task(String title, TaskType type, DateTime? dueAt, {String careRecipientId = 'proche-1'}) =>
    Task(id: title, careRecipientId: careRecipientId, title: title, type: type, dueAt: dueAt);

void main() {
  testWidgets('affiche les tâches, la plus proche échéance en haut', (tester) async {
    await tester.pumpWidget(_app(_listing(Result.ok([
      _task('Acheter les médicaments', TaskType.course, DateTime(2026, 12, 12, 10, 5)),
      _task('Rembourser le taxi', TaskType.depense, null),
      _task('Cardiologue', TaskType.rdv, DateTime(2026, 12, 9, 14, 30)),
    ]))));
    await tester.pumpAndSettle();

    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(titles, ['Cardiologue', 'Acheter les médicaments', 'Rembourser le taxi']);
    expect(find.text('Rendez-vous, le 9 décembre 2026 à 14 h 30'), findsOneWidget);
    expect(find.text('Course, le 12 décembre 2026 à 10 h 05'), findsOneWidget);
    expect(find.text('Dépense, sans échéance'), findsOneWidget);
  });

  testWidgets('le dit en une phrase quand il n\'y a aucune tâche', (tester) async {
    await tester.pumpWidget(_app(_listing(const Result.ok([]))));
    await tester.pumpAndSettle();

    expect(find.text("Aucune tâche n'est prévue pour ce proche."), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('montre le chargement, puis l\'erreur en phrase, et réessaie', (tester) async {
    var calls = 0;
    var answer = Completer<Result<List<Task>>>();
    Future<Result<List<Task>>> listTasks({required String careRecipientId}) {
      calls++;
      return answer.future;
    }

    await tester.pumpWidget(_app(listTasks));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.err(
      AppError(AppErrorCode.unexpected, "Le planning n'a pas pu se charger. Réessaie."),
    ));
    await tester.pumpAndSettle();
    expect(find.text("Le planning n'a pas pu se charger. Réessaie."), findsOneWidget);

    answer = Completer();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(const Result.ok([]));
    await tester.pumpAndSettle();
    expect(find.text("Aucune tâche n'est prévue pour ce proche."), findsOneWidget);
  });

  testWidgets('recharge quand le proche change, sans afficher l\'ancienne réponse', (tester) async {
    final pending = <String, Completer<Result<List<Task>>>>{};
    Future<Result<List<Task>>> listTasks({required String careRecipientId}) =>
        (pending[careRecipientId] = Completer()).future;
    Task taskOf(String id) => _task('Tâche de $id', TaskType.rdv, null, careRecipientId: id);

    await tester.pumpWidget(_app(listTasks, careRecipientId: 'proche-1'));
    await tester.pumpWidget(_app(listTasks, careRecipientId: 'proche-2'));
    expect(pending.keys, ['proche-1', 'proche-2']);

    pending['proche-2']!.complete(Result.ok([taskOf('proche-2')]));
    await tester.pumpAndSettle();
    pending['proche-1']!.complete(Result.ok([taskOf('proche-1')]));
    await tester.pumpAndSettle();

    expect(find.text('Tâche de proche-2'), findsOneWidget);
    expect(find.text('Tâche de proche-1'), findsNothing);
  });
}
