import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/complete_task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks_of_type.dart';
import 'package:vca_tasks/src/domain/usecases/take_task.dart';
import 'package:vca_tasks/src/presentation/task_detail_page.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

const _take = "Je m'en occupe";

Task _task({TaskStatus status = TaskStatus.aFaire, String? assignedTo}) => Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Cardiologue',
      type: TaskType.rdv,
      dueAt: null,
      status: status,
      assignedTo: assignedTo,
    );

final _changes = <Task>[];

Future<FakeTaskRepository> _open(WidgetTester tester, Task task) async {
  final repo = FakeTaskRepository(Result.ok([task]));
  await tester.pumpWidget(MaterialApp(
    home: TaskDetailPage(
      key: UniqueKey(),
      task: task,
      currentUserId: 'moi',
      takeTask: makeTakeTask(repository: repo, currentUserId: () => 'moi'),
      completeTask: makeCompleteTask(repository: repo),
      onTaskChanged: _changes.add,
    ),
  ));
  return repo;
}

String? _field(WidgetTester tester, String label) =>
    (tester.widget<ListTile>(find.widgetWithText(ListTile, label)).subtitle! as Text).data;

Finder _button(String label) =>
    find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(_button(label)).onPressed != null;

void main() {
  setUp(_changes.clear);

  testWidgets("les boutons suivent l'état de la tâche", (tester) async {
    await _open(tester, _task());
    expect([_button(_take), _button('Fait')], everyElement(findsOneWidget));

    await _open(tester, _task(status: TaskStatus.prisEnCharge, assignedTo: 'profil-2'));
    expect(_button(_take), findsNothing);
    expect(_button('Fait'), findsOneWidget);

    await _open(tester, _task(status: TaskStatus.fait, assignedTo: 'profil-2'));
    expect([_button(_take), _button('Fait')], everyElement(findsNothing));

    await tester.pumpWidget(MaterialApp(home: TaskDetailPage(task: _task(), currentUserId: 'moi')));
    expect([_button(_take), _button('Fait')], everyElement(findsNothing));
  });

  testWidgets("« Je m'en occupe » me désigne responsable et montre le nouveau statut", (tester) async {
    final repo = await _open(tester, _task());

    await tester.tap(find.text(_take));
    await tester.pumpAndSettle();

    expect(repo.lastAssigneeId, 'moi');
    expect(_field(tester, 'Responsable'), 'Toi');
    expect(_field(tester, 'Statut'), 'Pris en charge');
    expect(_button(_take), findsNothing);
    expect(find.text("C'est noté, tu t'en occupes."), findsOneWidget);
    expect(_changes.single.status, TaskStatus.prisEnCharge);
  });

  testWidgets('« Fait » : annuler ne change rien, enregistrer garde la note saisie', (tester) async {
    final repo = await _open(tester, _task(status: TaskStatus.prisEnCharge, assignedTo: 'moi'));
    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(repo.updates, 0);

    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Note (facultative)'), 'Tout va bien.');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(repo.lastNote, 'Tout va bien.');
    expect(_field(tester, 'Statut'), 'Fait');
    expect(_field(tester, 'Note'), 'Tout va bien.');
    expect(_button('Fait'), findsNothing);
    expect(find.text('Tâche marquée faite.'), findsOneWidget);
    expect(_changes.single.status, TaskStatus.fait);
  });

  testWidgets('au retour, le planning montre le nouveau statut sans se recharger', (tester) async {
    final repo = FakeTaskRepository(Result.ok([_task()]));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: 'proche-1',
          listTasks: makeListTasks(repository: repo),
          listTasksOfType: makeListTasksOfType(repository: repo),
          currentUserId: () => 'moi',
          takeTask: makeTakeTask(repository: repo, currentUserId: () => 'moi'),
          completeTask: makeCompleteTask(repository: repo),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Personne'), findsOneWidget);

    await tester.tap(find.text('Cardiologue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_take));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(TaskDetailPage), findsNothing);
    expect(find.text('Pris en charge'), findsOneWidget);
    expect(repo.calls, 1);
  });

  testWidgets("pendant l'envoi les boutons sont désactivés, puis l'erreur s'affiche", (tester) async {
    final repo = await _open(tester, _task());
    repo
      ..gate = Completer<void>()
      ..updateError = const AppError(AppErrorCode.conflict, "Quelqu'un vient de la prendre.");

    await tester.tap(find.text(_take));
    await tester.pump();
    expect(_enabled(tester, _take), isFalse);
    expect(_enabled(tester, 'Fait'), isFalse);

    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text("Quelqu'un vient de la prendre."), findsOneWidget);
    expect(_field(tester, 'Statut'), 'À faire');
    expect(_enabled(tester, _take), isTrue);
    expect(_changes, isEmpty);
  });
}
