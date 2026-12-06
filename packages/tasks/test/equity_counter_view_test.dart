import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/can_see_equity_counter.dart';
import 'package:vca_tasks/src/domain/usecases/get_equity_counter.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks_of_type.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

final _nbsp = String.fromCharCode(0xa0);

Widget _app(FakeTaskRepository repo,
        {String? careRecipientId = 'proche-1',
        GetEquityCounter? getEquityCounter,
        CanSeeEquityCounter? canSeeEquityCounter}) =>
    MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: careRecipientId,
          listTasks: makeListTasks(repository: repo),
          listTasksOfType: makeListTasksOfType(repository: repo),
          currentUserId: () => 'moi',
          getEquityCounter: getEquityCounter ??
              makeGetEquityCounter(repository: repo, currentUserId: () => 'moi'),
          canSeeEquityCounter: canSeeEquityCounter ??
              makeCanSeeEquityCounter(repository: repo, currentUserId: () => 'moi'),
        ),
      ),
    );

Task _done(String id, TaskType type, {String? assignedTo, String? paidBy, double? amount}) => Task(
      id: id,
      careRecipientId: 'proche-1',
      title: id,
      type: type,
      dueAt: null,
      status: TaskStatus.fait,
      assignedTo: assignedTo,
      paidBy: paidBy,
      amount: amount,
    );

FakeTaskRepository _repo() => FakeTaskRepository(Result.ok([
      _done('Cardiologue', TaskType.rdv, assignedTo: 'moi'),
      _done('Courses', TaskType.course, assignedTo: 'moi'),
      _done('Loyer', TaskType.depense, assignedTo: 'moi', paidBy: 'profil-mia', amount: 1234.5),
    ]))
  ..payers = const Result.ok([
    Payer(profileId: 'moi', displayName: 'Moi'),
    Payer(profileId: 'profil-mia', displayName: 'Mia'),
    Payer(profileId: 'profil-leo'),
  ]);

Future<void> _openEquity(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('Équité'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("montre à l'aidant principal qui fait quoi et qui paie quoi, en euros", (tester) async {
    await tester.pumpWidget(_app(_repo()..principals = {'moi'}));
    await _openEquity(tester);

    expect(find.text("Compteur d'équité"), findsOneWidget);
    final names = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(names, ['Toi', 'Mia', 'Un membre du cercle']);
    expect(find.text('Tâches faites : 3'), findsOneWidget);
    expect(find.text('Dépenses payées : 1${_nbsp}234,50$_nbsp€'), findsOneWidget);
  });

  testWidgets('montre à zéro un membre sans tâche ni dépense', (tester) async {
    await tester.pumpWidget(_app(_repo()..principals = {'moi'}));
    await _openEquity(tester);

    final leo = find.ancestor(of: find.text('Un membre du cercle'), matching: find.byType(ListTile));
    expect(find.descendant(of: leo, matching: find.text('Tâches faites : 0')), findsOneWidget);
    expect(find.descendant(of: leo, matching: find.text('Dépenses payées : 0,00$_nbsp€')),
        findsOneWidget);
  });

  testWidgets("n'affiche pas le compteur à un membre qui n'est pas principal", (tester) async {
    final repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.text('Équité'), findsNothing);
    expect(repo.lastPrincipalCheck, ('proche-1', 'moi'));
    expect(find.text('Cardiologue', skipOffstage: false), findsOneWidget);
  });

  testWidgets("ouvrir le planning ne charge les tâches qu'une fois pour vérifier le rôle",
      (tester) async {
    final repo = _repo()..principals = {'moi'};
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.text('Équité'), findsOneWidget);
    expect(repo.calls, 1);
    expect(repo.payerLoads, 0);
  });

  testWidgets("après un échec de la vérification du rôle, « Réessayer » fait réapparaître « Équité »",
      (tester) async {
    const offline = AppError(AppErrorCode.unexpected, "Le planning n'a pas pu se charger. Réessaie.");
    final tasks = _repo().result;
    final repo = _repo()
      ..principals = {'moi'}
      ..principalError = const AppError(AppErrorCode.unexpected, 'Le cercle ne répond pas.')
      ..result = const Result.err(offline);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(find.text('Équité'), findsNothing);

    repo
      ..principalError = null
      ..result = tasks;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Cardiologue', skipOffstage: false), findsOneWidget);
    expect(find.text('Équité'), findsOneWidget);
  });

  testWidgets('cache le compteur, sans gêner le planning, quand le rôle ne se vérifie pas',
      (tester) async {
    final repo = _repo()
      ..principals = {'moi'}
      ..principalError = const AppError(AppErrorCode.unexpected, 'Le cercle ne répond pas.');
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.text('Équité'), findsNothing);
    expect(find.text('Le cercle ne répond pas.'), findsNothing);
    expect(find.text('Cardiologue', skipOffstage: false), findsOneWidget);
  });

  testWidgets("sans use case, l'écran n'affiche pas le compteur", (tester) async {
    final repo = _repo()..principals = {'moi'};
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TasksPage(
          careRecipientId: 'proche-1',
          listTasks: makeListTasks(repository: repo),
          listTasksOfType: makeListTasksOfType(repository: repo),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Équité'), findsNothing);
  });

  testWidgets('une erreur de chargement du compteur se lit et se réessaie', (tester) async {
    const error = AppError(AppErrorCode.unexpected, "Les membres du cercle n'ont pas pu se charger.");
    final repo = _repo()..principals = {'moi'};
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    repo.payers = const Result.err(error);
    await tester.tap(find.text('Équité'));
    await tester.pumpAndSettle();

    final message = find.text(error.message);
    expect(message, findsOneWidget);
    expect(
      tester.widget<Semantics>(find.ancestor(of: message, matching: find.byType(Semantics)).first)
          .properties
          .liveRegion,
      isTrue,
    );

    repo.payers = const Result.ok([Payer(profileId: 'moi', displayName: 'Moi')]);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Tâches faites : 3'), findsOneWidget);
  });

  testWidgets('montre un indicateur pendant le chargement du compteur', (tester) async {
    final gate = Completer<Result<EquityCounter?>>();
    await tester.pumpWidget(_app(_repo(),
        canSeeEquityCounter: (_) async => const Result.ok(true),
        getEquityCounter: (_, {period}) => gate.future));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Équité'));
    await tester.pump();

    expect(find.bySemanticsLabel("Chargement du compteur d'équité"), findsOneWidget);
    gate.complete(const Result.ok(EquityCounter([])));
    await tester.pumpAndSettle();
  });

  testWidgets("en changeant de proche, ne montre jamais le compteur de l'ancien", (tester) async {
    final repo = _repo()..principals = {'moi'};
    await tester.pumpWidget(_app(repo));
    await _openEquity(tester);
    expect(find.text('Mia'), findsOneWidget);

    repo.principals = {};
    await tester.pumpWidget(_app(repo, careRecipientId: 'proche-2'));
    await tester.pumpAndSettle();

    expect(find.text('Équité'), findsNothing);
    expect(find.text('Mia'), findsNothing);
    expect(repo.lastPrincipalCheck, ('proche-2', 'moi'));
    expect(find.text('Cardiologue', skipOffstage: false), findsOneWidget);
  });

  testWidgets('en changeant de proche, cache « Équité » tant que le rôle sur le nouveau est inconnu',
      (tester) async {
    final pending = Completer<Result<bool>>();
    Future<Result<bool>> check(String id) =>
        id == 'proche-1' ? Future.value(const Result.ok(true)) : pending.future;
    await tester.pumpWidget(_app(_repo(), canSeeEquityCounter: check));
    await tester.pumpAndSettle();
    expect(find.text('Équité'), findsOneWidget);

    await tester.pumpWidget(_app(_repo(), careRecipientId: 'proche-2', canSeeEquityCounter: check));
    await tester.pump();

    expect(find.text('Équité'), findsNothing);
    pending.complete(const Result.ok(false));
    await tester.pumpAndSettle();
  });

  testWidgets("ignore la réponse tardive d'une vérification pour l'ancien proche", (tester) async {
    final slow = Completer<Result<bool>>();
    Future<Result<bool>> check(String id) =>
        id == 'proche-1' ? slow.future : Future.value(const Result.ok(false));
    await tester.pumpWidget(_app(_repo(), canSeeEquityCounter: check));
    await tester.pump();
    await tester.pumpWidget(_app(_repo(), careRecipientId: 'proche-2', canSeeEquityCounter: check));
    await tester.pumpAndSettle();

    slow.complete(const Result.ok(true));
    await tester.pumpAndSettle();

    expect(find.text('Équité'), findsNothing);
  });
}
