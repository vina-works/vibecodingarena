import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/create_task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks_of_type.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

Task _task(String title, DateTime? dueAt) =>
    Task(id: title, careRecipientId: 'proche-1', title: title, type: TaskType.rdv, dueAt: dueAt);

Future<void> _openForm(WidgetTester tester, FakeTaskRepository repo) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: TasksPage(
        careRecipientId: 'proche-1',
        listTasks: makeListTasks(repository: repo),
        listTasksOfType: makeListTasksOfType(repository: repo),
        createTask: makeCreateTask(repository: repo, currentUserId: () => 'moi'),
        // Un autre jour que l'échéance proposée : le planning doit sauter au jour créé.
        now: () => DateTime(2000),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ajouter une tâche'));
  await tester.pumpAndSettle();
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, {String? title, String? type, String? amount}) async {
  if (title != null) await tester.enterText(find.widgetWithText(TextField, 'Titre'), title);
  if (type != null) {
    await _tapAndSettle(tester, find.byType(DropdownButtonFormField<TaskType>));
    await _tapAndSettle(tester, find.text(type).last);
  }
  if (amount != null) await tester.enterText(find.widgetWithText(TextField, 'Montant en euros'), amount);
}

Future<void> _submit(WidgetTester tester) =>
    _tapAndSettle(tester, find.widgetWithText(FilledButton, 'Ajouter'));

void main() {
  testWidgets("le formulaire a ses champs ; le montant ne vient qu'avec une dépense", (tester) async {
    await _openForm(tester, FakeTaskRepository(const Result.ok([])));

    for (final label in ['Titre', 'Type', 'Note']) {
      expect(find.widgetWithText(InputDecorator, label), findsOneWidget, reason: label);
    }
    expect(find.text('Échéance : sans échéance'), findsOneWidget);
    expect(find.text('Montant en euros'), findsNothing);
    await _fill(tester, type: 'Dépense');
    expect(find.text('Montant en euros'), findsOneWidget);
    await _fill(tester, type: 'Course');
    expect(find.text('Montant en euros'), findsNothing);
  });

  testWidgets("le message « Donne un titre » disparaît dès qu'on écrit le titre", (tester) async {
    await _openForm(tester, FakeTaskRepository(const Result.ok([])));

    await _submit(tester);
    expect(find.text(emptyTitleError.message), findsOneWidget);

    await _fill(tester, title: 'Pharmacie');
    await tester.pump();

    expect(find.text(emptyTitleError.message), findsNothing);
  });
  testWidgets("le message « Choisis le type » disparaît dès qu'on choisit un type", (tester) async {
    await _openForm(tester, FakeTaskRepository(const Result.ok([])));

    await _fill(tester, title: 'Pharmacie');
    await _submit(tester);
    expect(find.text(missingTypeError.message), findsOneWidget);

    await _fill(tester, type: 'Course');

    expect(find.text(missingTypeError.message), findsNothing);
  });

  testWidgets("un montant refusé disparaît avec son champ quand on quitte le type Dépense", (tester) async {
    await _openForm(tester, FakeTaskRepository(const Result.ok([])));

    await _fill(tester, title: 'Pharmacie', type: 'Dépense', amount: 'douze');
    await _submit(tester);
    expect(find.textContaining('montant'), findsWidgets);

    await _fill(tester, type: 'Course');

    expect(find.text('Montant en euros'), findsNothing);
    expect(find.textContaining('Écris le montant'), findsNothing);
  });

  testWidgets("un titre vide est refusé avec un message, rien n'est créé, la saisie reste", (tester) async {
    final repo = FakeTaskRepository(const Result.ok([]));
    await _openForm(tester, repo);
    await _fill(tester, type: 'Rendez-vous');
    await tester.enterText(find.widgetWithText(TextField, 'Note'), 'Carte vitale');

    await _submit(tester);

    expect(find.text(emptyTitleError.message), findsOneWidget);
    expect([repo.creations, find.text('Carte vitale').evaluate().length], [0, 1]);
  });

  testWidgets('le planning s\'ouvre sur le jour de la tâche créée', (tester) async {
    final repo = FakeTaskRepository(Result.ok(
        [_task('Passé', DateTime(2000)), _task('Futur', DateTime(2099)), _task('Sans date', null)]));
    await _openForm(tester, repo);
    await _fill(tester, title: 'Kiné', type: 'Rendez-vous');
    // L'échéance proposée est maintenant : entre « Passé » et « Futur ».
    await _tapAndSettle(tester, find.text('Choisir une échéance'));
    await _tapAndSettle(tester, find.text('OK'));
    await _tapAndSettle(tester, find.text('OK'));

    await _submit(tester);

    expect(find.text('Tâche ajoutée.'), findsOneWidget);
    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile, skipOffstage: false))
        .map((t) => (t.title! as Text).data);
    expect(titles, ['Kiné', 'Sans date']);
  });

  testWidgets('un montant illisible est refusé, un montant à la française est gardé', (tester) async {
    final repo = FakeTaskRepository(const Result.ok([]));
    await _openForm(tester, repo);
    await _fill(tester, title: 'Taxi', type: 'Dépense', amount: 'douze');

    await _submit(tester);
    expect([find.text(invalidAmountError.message).evaluate().length, repo.creations], [1, 0]);

    await _fill(tester, amount: '12,50');
    await _submit(tester);
    final created = (repo.result as Ok<List<Task>>).value.single;
    expect([created.title, created.type, created.amount], ['Taxi', TaskType.depense, 12.5]);
  });

  testWidgets('une erreur de la base laisse le formulaire ouvert, saisie gardée', (tester) async {
    const forbidden = AppError(AppErrorCode.forbidden, "Tu n'as pas le droit d'ajouter une tâche pour ce proche.");
    await _openForm(tester, FakeTaskRepository(const Result.ok([]))..createError = forbidden);
    await _fill(tester, title: 'Kiné', type: 'Rendez-vous');

    await _submit(tester);

    expect(find.text(forbidden.message), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Kiné'), findsOneWidget);
  });
}
