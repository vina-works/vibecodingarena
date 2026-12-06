import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks_of_type.dart';
import 'package:vca_tasks/src/presentation/task_detail_page.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

Widget _app(List<Task> tasks, {String? currentUserId = 'moi'}) {
  final repo = FakeTaskRepository(Result.ok(tasks));
  return MaterialApp(
    home: Scaffold(
      body: TasksPage(
        careRecipientId: 'proche-1',
        listTasks: makeListTasks(repository: repo),
        listTasksOfType: makeListTasksOfType(repository: repo),
        currentUserId: () => currentUserId,
        now: () => DateTime(2026, 12, 9),
      ),
    ),
  );
}

/// Les tâches passent sous le calendrier : on fait défiler jusqu'à la ligne avant de la toucher.
Future<void> _openTask(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title, skipOffstage: false));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Task _task(
  String title, {
  TaskType type = TaskType.rdv,
  DateTime? dueAt,
  String? assignedTo,
  String? assigneeName,
  String note = '',
  double? amount,
}) =>
    Task(
      id: title,
      careRecipientId: 'proche-1',
      title: title,
      type: type,
      dueAt: dueAt,
      assignedTo: assignedTo,
      assigneeName: assigneeName,
      note: note,
      amount: amount,
    );

/// Valeur affichée sous le libellé [label] de la page de détail.
String? _field(WidgetTester tester, String label) {
  final tile = tester.widget<ListTile>(
    find.descendant(
      of: find.byType(TaskDetailPage),
      matching: find.widgetWithText(ListTile, label),
    ),
  );
  return (tile.subtitle! as Text).data;
}

void main() {
  testWidgets('un tap ouvre le détail : type, échéance, responsable et note', (tester) async {
    await tester.pumpWidget(_app([
      _task(
        'Cardiologue',
        dueAt: DateTime(2026, 12, 9, 14, 30),
        assignedTo: 'profil-2',
        assigneeName: 'Bob',
        note: 'Prendre la carte vitale.',
      ),
    ]));
    await tester.pumpAndSettle();

    await _openTask(tester, 'Cardiologue');

    expect(find.byType(TaskDetailPage), findsOneWidget);
    expect(_field(tester, 'Type'), 'Rendez-vous');
    expect(_field(tester, 'Échéance'), 'Le 9 décembre 2026 à 14 h 30');
    expect(_field(tester, 'Responsable'), 'Bob');
    expect(_field(tester, 'Note'), 'Prendre la carte vitale.');
  });

  testWidgets('sans responsable ni note ni échéance, le détail le dit', (tester) async {
    await tester.pumpWidget(_app([_task('Acheter le pain', type: TaskType.course)]));
    await tester.pumpAndSettle();

    await _openTask(tester, 'Acheter le pain');

    expect(_field(tester, 'Responsable'), "Personne pour l'instant");
    expect(_field(tester, 'Échéance'), "Pas d'échéance");
    expect(_field(tester, 'Note'), 'Aucune note');
  });

  testWidgets('écrit « Toi » quand le responsable est le profil connecté', (tester) async {
    await tester.pumpWidget(_app([_task('Cardiologue', assignedTo: 'moi', assigneeName: 'Alice')]));
    await tester.pumpAndSettle();

    await _openTask(tester, 'Cardiologue');

    expect(_field(tester, 'Responsable'), 'Toi');
  });

  testWidgets("sans pseudo lisible, le responsable reste anonyme, jamais l'identifiant", (tester) async {
    await tester.pumpWidget(_app([_task('Cardiologue', assignedTo: 'profil-secret')]));
    await tester.pumpAndSettle();

    await _openTask(tester, 'Cardiologue');

    expect(_field(tester, 'Responsable'), 'Un membre du cercle');
    expect(find.textContaining('profil-secret'), findsNothing);
  });

  testWidgets('le retour ramène au planning, à la même position', (tester) async {
    var loads = 0;
    final tasks = [
      for (var i = 0; i < 40; i++) _task('Tâche $i', dueAt: DateTime(2026, 12, 1, 8, i)),
    ];
    final repo = FakeTaskRepository(Result.ok(tasks));
    final listTasks = makeListTasks(repository: repo);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: 'proche-1',
          listTasks: ({required String careRecipientId}) {
            loads++;
            return listTasks(careRecipientId: careRecipientId);
          },
          listTasksOfType: makeListTasksOfType(repository: repo),
          now: () => DateTime(2026, 12, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Tâche 25'), 200);
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;
    expect(offset, greaterThan(0));

    await tester.tap(find.text('Tâche 25'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailPage), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(TaskDetailPage), findsNothing);
    expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels, offset);
    expect(find.text('Tâche 25'), findsOneWidget);
    expect(loads, 1);
  });

  testWidgets('une ligne de la vue Dépenses ouvre aussi le détail, avec le montant', (tester) async {
    await tester.pumpWidget(_app([
      _task('Rembourser le taxi', type: TaskType.depense, amount: 23.5),
    ]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dépenses'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rembourser le taxi'));
    await tester.pumpAndSettle();

    expect(_field(tester, 'Type'), 'Dépense');
    expect(_field(tester, 'Montant'), '23,50 €');
  });
}
