import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/presentation/task_status_badge.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

Task _task(String title, TaskStatus status, {String? assignedTo}) => Task(
      id: title,
      careRecipientId: 'proche-1',
      title: title,
      type: TaskType.rdv,
      dueAt: null,
      status: status,
      assignedTo: assignedTo,
    );

Future<Result<List<Task>>> _noExpenses({required String careRecipientId, required TaskType type}) =>
    fail('la vue Dépenses ne doit pas se charger');

/// Pastille de la ligne du planning dont le titre est [title].
Finder _badgeOf(String title) => find.descendant(
      of: find.widgetWithText(ListTile, title),
      matching: find.byType(TaskStatusBadge),
    );

Color _dotColor(WidgetTester tester, Finder badge) {
  final dot = tester.widget<DecoratedBox>(
    find.descendant(of: badge, matching: find.byKey(const ValueKey('task-status-dot'))),
  );
  return (dot.decoration as BoxDecoration).color!;
}

void main() {
  testWidgets('chaque ligne du planning montre sa pastille, libellé écrit et lu', (tester) async {
    final semantics = tester.ensureSemantics();
    // Un écran haut : les tâches sans échéance passent sous le calendrier.
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tasks = [
      _task('Sans personne', TaskStatus.aFaire),
      _task('Proposée', TaskStatus.aFaire, assignedTo: 'profil-1'),
      _task('Attend', TaskStatus.enAttente),
      _task('Prise', TaskStatus.prisEnCharge, assignedTo: 'profil-1'),
      _task('Finie', TaskStatus.fait, assignedTo: 'profil-1'),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: 'proche-1',
          listTasks: makeListTasks(repository: FakeTaskRepository(Result.ok(tasks))),
          listTasksOfType: _noExpenses,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    const expected = {
      'Sans personne': ('Personne', Color(0xFFC62828)),
      'Proposée': ('À faire', Color(0xFF757575)),
      'Attend': ('En attente', Color(0xFFF9A825)),
      'Prise': ('Pris en charge', Color(0xFF2E7D32)),
      'Finie': ('Fait', Color(0xFF757575)),
    };
    for (final MapEntry(key: title, value: (label, color)) in expected.entries) {
      final badge = _badgeOf(title);
      expect(badge, findsOneWidget, reason: title);
      // La couleur n'est pas seule : le libellé est écrit à côté du point.
      expect(find.descendant(of: badge, matching: find.text(label)), findsOneWidget, reason: title);
      expect(_dotColor(tester, badge), color, reason: title);
      // Le lecteur d'écran lit la ligne entière, statut compris.
      final row = tester.getSemantics(find.widgetWithText(ListTile, title));
      expect(row.label, contains('Statut : $label'), reason: title);
    }
    semantics.dispose();
  });

  testWidgets('tient sur 375 px avec un texte agrandi deux fois', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final task = Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Accompagner maman chez le cardiologue',
      type: TaskType.accompagnement,
      dueAt: DateTime(2026, 12, 9, 14, 30),
      status: TaskStatus.prisEnCharge,
      assignedTo: 'profil-1',
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: 'proche-1',
          listTasks: makeListTasks(repository: FakeTaskRepository(Result.ok([task]))),
          listTasksOfType: _noExpenses,
          now: () => DateTime(2026, 12, 9),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // La ligne du jour passe sous le calendrier : on la fait venir à l'écran.
    await tester.scrollUntilVisible(find.text('Pris en charge'), 300);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Pris en charge'), findsOneWidget);
  });

  testWidgets('le libellé reste foncé, même sur le fond jaune', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: TaskStatusBadge(indication: TaskStatusIndication.waiting)),
    ));

    final text = tester.widget<Text>(find.text('En attente'));
    expect(text.style?.color, const Color(0xDE000000));
    expect(taskStatusColors(TaskStatusIndication.waiting).background, const Color(0xFFFFF8E1));
  });
}
