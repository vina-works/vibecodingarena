import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks_of_type.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

Widget _app(FakeTaskRepository repo) => MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: 'proche-1',
          listTasks: makeListTasks(repository: repo),
          listTasksOfType: makeListTasksOfType(repository: repo),
        ),
      ),
    );

Widget _appWith(ListTasksOfType listTasksOfType) => MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: 'proche-1',
          listTasks: makeListTasks(repository: FakeTaskRepository(const Result.ok([]))),
          listTasksOfType: listTasksOfType,
        ),
      ),
    );

Task _task(String title, TaskType type, {DateTime? dueAt, TaskStatus? status, double? amount}) =>
    Task(
      id: title,
      careRecipientId: 'proche-1',
      title: title,
      type: type,
      dueAt: dueAt,
      status: status ?? TaskStatus.aFaire,
      amount: amount,
    );

Future<void> _openExpenses(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('Dépenses'));
  await tester.pumpAndSettle();
}

final _nbsp = String.fromCharCode(0xa0);

void main() {
  testWidgets('montre les dépenses avec titre, montant et statut, sans les autres tâches',
      (tester) async {
    await tester.pumpWidget(_app(FakeTaskRepository(Result.ok([
      _task('Cardiologue', TaskType.rdv, dueAt: DateTime(2026, 12, 9)),
      _task('Loyer', TaskType.depense,
          dueAt: DateTime(2026, 12, 31), status: TaskStatus.enAttente, amount: 1234.5),
      _task('Taxi', TaskType.depense,
          dueAt: DateTime(2026, 12, 7), status: TaskStatus.fait, amount: 23),
      _task('Pharmacie', TaskType.depense, status: TaskStatus.prisEnCharge),
    ]))));
    await _openExpenses(tester);

    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(titles, ['Taxi', 'Loyer', 'Pharmacie']);
    expect(find.text('Cardiologue'), findsNothing);
    expect(find.text('1${_nbsp}234,50$_nbsp€'), findsOneWidget);
    expect(find.text('23,00$_nbsp€'), findsOneWidget);
    expect(find.text('Statut : En attente'), findsOneWidget);
    expect(find.text('Statut : Fait'), findsOneWidget);
    expect(find.text('Statut : Pris en charge'), findsOneWidget);
  });

  testWidgets('affiche « Montant à préciser » pour une dépense sans montant', (tester) async {
    await tester.pumpWidget(_app(FakeTaskRepository(Result.ok([
      _task('Pharmacie', TaskType.depense),
    ]))));
    await _openExpenses(tester);

    expect(find.text('Montant à préciser'), findsOneWidget);
    expect(find.text('Statut : À faire'), findsOneWidget);
  });

  testWidgets('le dit en une phrase quand il n\'y a aucune dépense', (tester) async {
    await tester.pumpWidget(_app(FakeTaskRepository(Result.ok([
      _task('Cardiologue', TaskType.rdv),
    ]))));
    await _openExpenses(tester);

    expect(find.text("Aucune dépense n'est prévue pour ce proche."), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('montre l\'erreur en phrase, puis réessaie', (tester) async {
    var calls = 0;
    var answer = Completer<Result<List<Task>>>();
    Future<Result<List<Task>>> listTasksOfType({
      required String careRecipientId,
      required TaskType type,
    }) {
      calls++;
      expect(type, TaskType.depense);
      return answer.future;
    }

    await tester.pumpWidget(_appWith(listTasksOfType));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dépenses'));
    await tester.pump();
    expect(find.bySemanticsLabel('Chargement des dépenses'), findsOneWidget);

    answer.complete(const Result.err(
      AppError(AppErrorCode.unexpected, "Le planning n'a pas pu se charger. Réessaie."),
    ));
    await tester.pumpAndSettle();
    expect(find.text("Le planning n'a pas pu se charger. Réessaie."), findsOneWidget);

    answer = Completer();
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(calls, 2);

    answer.complete(Result.ok([_task('Taxi', TaskType.depense, amount: 23)]));
    await tester.pumpAndSettle();
    expect(find.text('23,00$_nbsp€'), findsOneWidget);
  });

  testWidgets('revient au planning complet', (tester) async {
    await tester.pumpWidget(_app(FakeTaskRepository(Result.ok([
      _task('Cardiologue', TaskType.rdv),
      _task('Taxi', TaskType.depense, amount: 23),
    ]))));
    await _openExpenses(tester);
    expect(find.text('Cardiologue'), findsNothing);

    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();

    expect(find.text('Cardiologue', skipOffstage: false), findsOneWidget);
    expect(find.text('Dépense, sans échéance', skipOffstage: false), findsOneWidget);
    expect(find.text('23,00$_nbsp€'), findsNothing);
  });
}
