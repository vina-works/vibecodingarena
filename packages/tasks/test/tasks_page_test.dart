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
          now: () => DateTime(2026, 12, 9, 8),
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
  List<String?> titles(WidgetTester tester) => tester
      .widgetList<ListTile>(find.byType(ListTile, skipOffstage: false))
      .map((tile) => (tile.title! as Text).data)
      .toList();

  testWidgets('montre le mois, puis les tâches du jour choisi et celles sans échéance', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        _listing(
          Result.ok([
            _task('Cardiologue', TaskType.rdv, DateTime(2026, 12, 9, 14, 30)),
            _task('Kiné', TaskType.rdv, DateTime(2026, 12, 9, 17)),
            _task('Acheter les médicaments', TaskType.course, DateTime(2026, 12, 12, 10, 5)),
            _task('Rembourser le taxi', TaskType.depense, null),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Mercredi 9 décembre'), findsOneWidget);
    expect(find.text('Sans échéance', skipOffstage: false), findsOneWidget);
    expect(titles(tester), ['Cardiologue', 'Kiné', 'Rembourser le taxi']);
    expect(find.text('Rendez-vous, le 9 décembre 2026 à 14 h 30'), findsOneWidget);
    expect(find.text('Dépense, sans échéance', skipOffstage: false), findsOneWidget);

    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();
    expect(find.text('Samedi 12 décembre'), findsOneWidget);
    expect(titles(tester), ['Acheter les médicaments', 'Rembourser le taxi']);

    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(find.text("Rien n'est prévu ce jour."), findsOneWidget);
    expect(titles(tester), ['Rembourser le taxi']);
  });

  testWidgets('marque chaque jour du statut le plus urgent de ses tâches', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        _listing(
          Result.ok([
            Task(
              id: 'a',
              careRecipientId: 'proche-1',
              title: 'Pharmacie',
              type: TaskType.course,
              dueAt: DateTime(2026, 12, 10, 10),
            ),
            Task(
              id: 'b',
              careRecipientId: 'proche-1',
              title: 'Appel',
              type: TaskType.rdv,
              dueAt: DateTime(2026, 12, 10, 18),
              status: TaskStatus.prisEnCharge,
              assignedTo: 'p',
            ),
            Task(
              id: 'c',
              careRecipientId: 'proche-1',
              title: 'Atelier',
              type: TaskType.rdv,
              dueAt: DateTime(2026, 12, 11, 13),
              status: TaskStatus.prisEnCharge,
              assignedTo: 'p',
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel("10 décembre, il manque quelqu'un"), findsOneWidget);
    expect(find.bySemanticsLabel('11 décembre, tout est pris en charge'), findsOneWidget);
    expect(find.bySemanticsLabel("9 décembre, aujourd'hui"), findsOneWidget);
    expect(find.text('Tout est pris en charge'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('change de mois et garde les tâches de ce mois', (tester) async {
    await tester.pumpWidget(
      _app(_listing(Result.ok([_task('Vœux', TaskType.rdv, DateTime(2027, 1, 1, 11))]))),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Janv.'));
    await tester.pumpAndSettle();
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Vendredi 1 janvier'), findsOneWidget);
    expect(titles(tester), ['Vœux']);

    await tester.tap(find.text('Déc.'));
    await tester.pumpAndSettle();
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Mercredi 9 décembre'), findsOneWidget);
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

    expect(find.text('Tâche de proche-2', skipOffstage: false), findsOneWidget);
    expect(find.text('Tâche de proche-1', skipOffstage: false), findsNothing);
  });
}
