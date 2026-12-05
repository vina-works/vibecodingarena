import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/complete_task.dart';
import 'package:vca_tasks/src/domain/usecases/take_task.dart';
import 'package:vca_tasks/src/presentation/task_detail_page.dart';

import 'fake_task_repository.dart';

Task _task({TaskStatus status = TaskStatus.aFaire, String? assignedTo, String note = ''}) => Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Cardiologue',
      type: TaskType.rdv,
      dueAt: null,
      status: status,
      assignedTo: assignedTo,
      assigneeName: assignedTo == null ? null : 'Bob',
      note: note,
    );

final _changes = <Task>[];

Widget _detail(Task task, FakeTaskRepository repo) => MaterialApp(
      home: TaskDetailPage(
        task: task,
        currentUserId: 'moi',
        takeTask: makeTakeTask(repository: repo, currentUserId: () => 'moi'),
        completeTask: makeCompleteTask(repository: repo),
        onTaskChanged: _changes.add,
      ),
    );

String? _field(WidgetTester tester, String label) =>
    (tester.widget<ListTile>(find.widgetWithText(ListTile, label)).subtitle! as Text).data;

Finder _button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(_button(label)).onPressed != null;

void main() {
  setUp(_changes.clear);

  testWidgets("sur une tâche libre, les deux boutons s'affichent", (tester) async {
    final task = _task();
    await tester.pumpWidget(_detail(task, FakeTaskRepository(Result.ok([task]))));

    expect(_button("Je m'en occupe"), findsOneWidget);
    expect(_button('Fait'), findsOneWidget);
  });

  testWidgets("une tâche qui a un responsable n'offre que « Fait »", (tester) async {
    final task = _task(status: TaskStatus.prisEnCharge, assignedTo: 'profil-2');
    await tester.pumpWidget(_detail(task, FakeTaskRepository(Result.ok([task]))));

    expect(_button("Je m'en occupe"), findsNothing);
    expect(_button('Fait'), findsOneWidget);
  });

  testWidgets("une tâche faite n'offre plus aucune action", (tester) async {
    final task = _task(status: TaskStatus.fait, assignedTo: 'profil-2');
    await tester.pumpWidget(_detail(task, FakeTaskRepository(Result.ok([task]))));

    expect(_button("Je m'en occupe"), findsNothing);
    expect(_button('Fait'), findsNothing);
  });

  testWidgets('sans use cases, le détail reste en lecture seule', (tester) async {
    await tester.pumpWidget(MaterialApp(home: TaskDetailPage(task: _task(), currentUserId: 'moi')));

    expect(_button("Je m'en occupe"), findsNothing);
    expect(_button('Fait'), findsNothing);
  });

  testWidgets("« Je m'en occupe » me désigne responsable et montre le nouveau statut", (tester) async {
    final task = _task();
    final repo = FakeTaskRepository(Result.ok([task]));
    await tester.pumpWidget(_detail(task, repo));

    await tester.tap(find.text("Je m'en occupe"));
    await tester.pumpAndSettle();

    expect(repo.lastAssigneeId, 'moi');
    expect(_field(tester, 'Responsable'), 'Toi');
    expect(_field(tester, 'Statut'), 'Pris en charge');
    expect(_button("Je m'en occupe"), findsNothing);
    expect(find.text("C'est noté, tu t'en occupes."), findsOneWidget);
    expect(_changes.single.status, TaskStatus.prisEnCharge);
  });

  testWidgets('« Fait » enregistre la note saisie et montre le nouveau statut', (tester) async {
    final task = _task(status: TaskStatus.prisEnCharge, assignedTo: 'moi');
    final repo = FakeTaskRepository(Result.ok([task]));
    await tester.pumpWidget(_detail(task, repo));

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

  testWidgets("annuler la note ne change rien à la tâche", (tester) async {
    final task = _task();
    final repo = FakeTaskRepository(Result.ok([task]));
    await tester.pumpWidget(_detail(task, repo));

    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(repo.updates, 0);
    expect(_field(tester, 'Statut'), 'À faire');
    expect(_changes, isEmpty);
  });

  testWidgets("une erreur s'affiche en phrase et la tâche ne change pas", (tester) async {
    final task = _task();
    final repo = FakeTaskRepository(Result.ok([task]))
      ..updateError = const AppError(AppErrorCode.conflict, "Quelqu'un vient de la prendre.");
    await tester.pumpWidget(_detail(task, repo));

    await tester.tap(find.text("Je m'en occupe"));
    await tester.pumpAndSettle();

    expect(find.text("Quelqu'un vient de la prendre."), findsOneWidget);
    expect(_field(tester, 'Statut'), 'À faire');
    expect(_enabled(tester, "Je m'en occupe"), isTrue);
    expect(_changes, isEmpty);
  });

  testWidgets("pendant l'envoi, les boutons sont désactivés", (tester) async {
    final task = _task();
    final repo = FakeTaskRepository(Result.ok([task]))..gate = Completer<void>();
    await tester.pumpWidget(_detail(task, repo));

    await tester.tap(find.text("Je m'en occupe"));
    await tester.pump();

    expect(_enabled(tester, "Je m'en occupe"), isFalse);
    expect(_enabled(tester, 'Fait'), isFalse);
    await tester.tap(find.text("Je m'en occupe"), warnIfMissed: false);
    expect(repo.updates, 1);

    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'Fait'), isTrue);
  });
}
