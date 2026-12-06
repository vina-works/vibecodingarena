import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/complete_task.dart';
import 'package:vca_tasks/src/domain/usecases/create_task.dart';
import 'package:vca_tasks/src/domain/usecases/list_week_tasks.dart';
import 'package:vca_tasks/src/domain/usecases/take_task.dart';
import 'package:vca_tasks/src/presentation/week_page.dart';

import 'fake_task_repository.dart';

Task _task(
  String id,
  String title,
  DateTime due, {
  TaskStatus status = TaskStatus.aFaire,
  String? assignedTo,
  String? assigneeName,
}) => Task(
  id: id,
  careRecipientId: 'proche-1',
  title: title,
  type: TaskType.course,
  dueAt: due,
  status: status,
  assignedTo: assignedTo,
  assigneeName: assigneeName,
);

FakeTaskRepository _repo() => FakeTaskRepository(
  Result.ok([
    _task('t-1', 'Pharmacie', DateTime(2026, 12, 10, 10)),
    _task('t-2', 'Coiffeur', DateTime(2026, 12, 11, 9, 30)),
    _task('t-3', 'Déjeuner', DateTime(2026, 12, 6, 12), status: TaskStatus.enAttente),
    _task(
      't-4',
      'Courses',
      DateTime(2026, 12, 8),
      status: TaskStatus.prisEnCharge,
      assignedTo: 'profil-kate',
      assigneeName: 'Kate',
    ),
  ]),
);

Widget _app(FakeTaskRepository repo, {String careRecipientId = 'proche-1'}) => MaterialApp(
  theme: buildSimoneTheme(),
  home: Scaffold(
    body: WeekPage(
      careRecipientId: careRecipientId,
      listWeekTasks: makeListWeekTasks(repository: repo),
      takeTask: makeTakeTask(repository: repo, currentUserId: () => 'moi'),
      currentUserId: () => 'moi',
      now: () => DateTime(2026, 12, 5, 15),
      createTask: makeCreateTask(repository: repo, currentUserId: () => 'moi'),
      completeTask: makeCompleteTask(repository: repo, currentUserId: () => 'moi'),
    ),
  ),
);

void main() {
  // Toute la semaine tient à l'écran : la liste ne construit pas ce qui dépasse.
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
    view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
  });

  testWidgets('montre la semaine en trois groupes, avec le nombre de chacun', (tester) async {
    await tester.pumpWidget(_app(_repo()));
    await tester.pumpAndSettle();

    expect(find.text('Cette semaine'), findsOneWidget);
    expect(find.text("Personne n'a encore pris (2)"), findsOneWidget);
    expect(find.text('En attente (1)'), findsOneWidget);
    expect(find.text('Pris en charge (1)'), findsOneWidget);
    expect(find.text('jeu. 10, 10 h 00'), findsOneWidget);
    expect(find.text('Pharmacie'), findsOneWidget);
    expect(find.text('Courses, Kate'), findsOneWidget);
    expect(find.text("Je m'en occupe"), findsNWidgets(2));
  });

  testWidgets("« Je m'en occupe » prend la tâche et la passe dans « Pris en charge »", (
    tester,
  ) async {
    final repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel("Je m'en occupe : Pharmacie"));
    await tester.pumpAndSettle();

    expect(repo.updates, 1);
    expect(find.text("Personne n'a encore pris (1)"), findsOneWidget);
    expect(find.text('Pharmacie, Toi'), findsOneWidget);
  });

  testWidgets('un refus de la prise en charge se lit sans casser la semaine', (tester) async {
    final repo = _repo()..updateError = alreadyTakenError;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel("Je m'en occupe : Pharmacie"));
    await tester.pumpAndSettle();

    expect(find.text(alreadyTakenError.message), findsOneWidget);
    expect(find.text('Pharmacie'), findsOneWidget);
    // La semaine se recharge : une tâche prise par un autre quitte « Personne ».
    expect(repo.calls, 2);
  });

  testWidgets("un refus de l'ancien cercle n'interrompt pas la nouvelle semaine", (tester) async {
    final old = _repo()
      ..gate = Completer<void>()
      ..updateError = alreadyTakenError;
    await tester.pumpWidget(_app(old));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel("Je m'en occupe : Pharmacie"));
    await tester.pump();

    final next = _repo();
    await tester.pumpWidget(_app(next, careRecipientId: 'proche-2'));
    await tester.pumpAndSettle();
    expect(tester.widgetList<FilledButton>(find.byType(FilledButton)).first.onPressed, isNotNull);

    old.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text(alreadyTakenError.message), findsNothing);
    expect(next.calls, 1);
  });

  testWidgets('dit quand rien n\'est prévu', (tester) async {
    await tester.pumpWidget(_app(FakeTaskRepository(const Result.ok([]))));
    await tester.pumpAndSettle();

    expect(find.text('Rien de prévu dans les 7 jours qui viennent.'), findsOneWidget);
  });

  testWidgets('une erreur se lit et se réessaie', (tester) async {
    const error = AppError(AppErrorCode.unexpected, "Le planning n'a pas pu se charger. Réessaie.");
    final repo = _repo();
    final tasks = repo.result;
    repo.result = const Result.err(error);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    final message = find.text(error.message);
    expect(
      tester
          .widget<Semantics>(find.ancestor(of: message, matching: find.byType(Semantics)).first)
          .properties
          .liveRegion,
      isTrue,
    );
    repo.result = tasks;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Pharmacie'), findsOneWidget);
  });

  testWidgets("respecte les règles d'accessibilité de Flutter", (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_repo()));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets("« J'ai payé » ouvre l'ajout réglé sur Dépense, puis enregistre la dépense faite", (
    tester,
  ) async {
    final repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text("J'ai payé"));
    await tester.pumpAndSettle();
    // Le type est déjà Dépense : le champ du montant est là sans rien choisir.
    await tester.enterText(find.widgetWithText(TextField, 'Titre'), 'Pharmacie de garde');
    await tester.enterText(find.widgetWithText(TextField, 'Montant en euros'), '12,50');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();

    final created = (repo.result as Ok<List<Task>>).value.last;
    expect((created.type, created.amount, created.status), (TaskType.depense, 12.5, TaskStatus.fait));
    expect(repo.lastPaidBy, 'moi');
    expect(find.text('Dépense enregistrée.'), findsOneWidget);
  });

  testWidgets("changer le type d'une dépense conserve la nouvelle tâche à faire", (tester) async {
    final repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text("J'ai payé"));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<TaskType>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Course').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Titre'), 'Courses demain');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();

    final created = (repo.result as Ok<List<Task>>).value.last;
    expect((created.type, created.status), (TaskType.course, TaskStatus.aFaire));
    expect(repo.updates, 0);
    expect(find.text('Tâche ajoutée au planning.'), findsOneWidget);
  });

  testWidgets("une dépense ajoutée mais pas marquée faite le dit, sans la perdre", (tester) async {
    final repo = _repo()..updateError = alreadyTakenError;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text("J'ai payé"));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Titre'), 'Taxi');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();

    expect(repo.creations, 1);
    // Restée à faire, la dépense peut tomber dans la semaine : l'Accueil se relit.
    expect(repo.calls, 2);
    expect(
      find.text("Dépense ajoutée au planning, mais pas encore marquée faite : ouvre-la dans Planning."),
      findsOneWidget,
    );
  });
}
