import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/usecases/complete_task.dart';
import 'package:vca_tasks/src/domain/usecases/list_payers.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks_of_type.dart';
import 'package:vca_tasks/src/domain/usecases/take_task.dart';
import 'package:vca_tasks/src/presentation/task_detail_page.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

import 'fake_task_repository.dart';

const _take = "Je m'en occupe";

/// Ouvre le détail de [task] depuis le planning, comme dans l'app.
Future<FakeTaskRepository> _open(WidgetTester tester, Task task,
    {bool actions = true, Result<List<Payer>>? payers}) async {
  final repo = FakeTaskRepository(Result.ok([task]));
  if (payers != null) repo.payers = payers;
  // Le détail d'une dépense a deux lignes de plus : un écran haut garde les
  // boutons visibles sans faire défiler la liste.
  tester.view.physicalSize = Size(tester.view.physicalSize.width, 3600);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    key: UniqueKey(),
    home: Scaffold(
      body: TasksPage(
        careRecipientId: 'proche-1',
        listTasks: makeListTasks(repository: repo),
        listTasksOfType: makeListTasksOfType(repository: repo),
        currentUserId: () => 'moi',
        takeTask: actions ? makeTakeTask(repository: repo, currentUserId: () => 'moi') : null,
        completeTask:
            actions ? makeCompleteTask(repository: repo, currentUserId: () => 'moi') : null,
        listPayers: actions ? makeListPayers(repository: repo) : null,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text(task.title));
  await tester.pumpAndSettle();
  return repo;
}

/// Une dépense « Pharmacie » prise en charge par un autre membre, pas encore
/// faite : « Toi » n'apparaît que dans le choix du payeur.
const _pharmacie = Task(
  id: 't-2',
  careRecipientId: 'proche-1',
  title: 'Pharmacie',
  type: TaskType.depense,
  dueAt: null,
  status: TaskStatus.prisEnCharge,
  assignedTo: 'profil-2',
  amount: 12.5,
);

const _whoPaid = 'Qui a payé ?';
const _notMember = "Tu n'as pas encore rejoint ce cercle : choisis le membre qui a payé.";
const _noPayer =
    "Tu n'as pas encore rejoint ce cercle, et aucun membre ne peut être désigné comme payeur.";

DropdownButtonFormField<String> _payerField(WidgetTester tester) =>
    tester.widget<DropdownButtonFormField<String>>(find.byType(DropdownButtonFormField<String>));

String? _field(WidgetTester tester, String label) =>
    (tester.widget<ListTile>(find.widgetWithText(ListTile, label)).subtitle! as Text).data;

Finder _button(String label) =>
    find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(_button(label)).onPressed != null;

void main() {
  testWidgets("les boutons suivent l'état de la tâche", (tester) async {
    await _open(tester, cardiologue());
    expect([_button(_take), _button('Fait')], everyElement(findsOneWidget));

    await _open(tester, cardiologue(status: TaskStatus.prisEnCharge, assignedTo: 'profil-2'));
    expect(_button(_take), findsNothing);
    expect(_button('Fait'), findsOneWidget);

    await _open(tester, cardiologue(status: TaskStatus.fait, assignedTo: 'profil-2'));
    expect([_button(_take), _button('Fait')], everyElement(findsNothing));

    await _open(tester, cardiologue(), actions: false);
    expect([_button(_take), _button('Fait')], everyElement(findsNothing));
  });

  testWidgets("« Je m'en occupe » me désigne responsable, et le planning le montre au retour",
      (tester) async {
    final repo = await _open(tester, cardiologue());

    await tester.tap(find.text(_take));
    await tester.pumpAndSettle();
    expect(_field(tester, 'Responsable'), 'Toi');
    expect(_field(tester, 'Statut'), 'Pris en charge');
    expect(_button(_take), findsNothing);
    expect(find.text("C'est noté, tu t'en occupes."), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailPage), findsNothing);
    expect(find.text('Pris en charge'), findsOneWidget);
    expect(repo.calls, 1);
  });

  testWidgets('« Fait » : annuler ne change rien, enregistrer garde la note saisie', (tester) async {
    final repo = await _open(tester, cardiologue(status: TaskStatus.prisEnCharge, assignedTo: 'moi'));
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
    expect(find.text('Tâche marquée faite.'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Fait'), findsOneWidget);
  });

  testWidgets("« Fait » sur une tâche qui n'est pas une dépense ne demande pas de payeur",
      (tester) async {
    final repo = await _open(tester, cardiologue(status: TaskStatus.prisEnCharge, assignedTo: 'moi'));
    expect(find.widgetWithText(ListTile, 'Payeur'), findsNothing);
    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();
    expect(find.text(_whoPaid), findsNothing);
    expect(repo.payerLoads, 0);
  });

  testWidgets('« Fait » sur une dépense propose les membres du cercle, moi par défaut',
      (tester) async {
    final repo = await _open(tester, _pharmacie);
    expect(_field(tester, 'Payeur'), 'Pas encore désigné');

    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();
    expect(find.text(_whoPaid), findsOneWidget);
    expect(_payerField(tester).initialValue, 'moi');
    expect(find.text('Toi'), findsOneWidget);

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(repo.lastPaidBy, 'moi');
    expect(_field(tester, 'Statut'), 'Fait');
    expect(_field(tester, 'Payeur'), 'Toi');
  });

  testWidgets('« Fait » sur une dépense enregistre le membre choisi comme payeur', (tester) async {
    final repo = await _open(tester, _pharmacie);
    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Toi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mia').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(repo.lastPaidBy, 'profil-mia');
    expect(_field(tester, 'Payeur'), 'Mia');
  });

  testWidgets("un invité qui n'a pas accepté ne se voit pas proposé comme payeur", (tester) async {
    // listPayers ne rend que les membres qui ont accepté : `moi` n'y est pas.
    final repo = await _open(tester, _pharmacie,
        payers: const Result.ok([Payer(profileId: 'profil-mia', displayName: 'Mia')]));
    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();

    expect(_payerField(tester).initialValue, isNull);
    expect(find.text('Toi'), findsNothing);
    expect(find.text(_notMember), findsOneWidget);
    expect(_enabled(tester, 'Enregistrer'), isFalse);

    await tester.tap(find.text(_whoPaid));
    await tester.pumpAndSettle();
    expect(find.text('Toi'), findsNothing);
    await tester.tap(find.text('Mia').last);
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'Enregistrer'), isTrue);

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(repo.lastPaidBy, 'profil-mia');
  });

  testWidgets("sans aucun membre à désigner, l'enregistrement reste impossible et l'écran le dit",
      (tester) async {
    await _open(tester, _pharmacie, payers: const Result.ok([]));
    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();

    expect(find.text('Toi'), findsNothing);
    expect(find.text(_noPayer), findsOneWidget);
    expect(_enabled(tester, 'Enregistrer'), isFalse);
  });

  testWidgets("si le cercle ne se charge pas, l'erreur s'affiche et je reste le payeur",
      (tester) async {
    final repo = await _open(tester, _pharmacie,
        payers: const Result.err(
            AppError(AppErrorCode.unexpected, "Les membres du cercle n'ont pas pu se charger.")));
    await tester.tap(find.text('Fait'));
    await tester.pumpAndSettle();
    expect(find.text("Les membres du cercle n'ont pas pu se charger. Tu restes le payeur."),
        findsOneWidget);
    expect(_payerField(tester).initialValue, 'moi');

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(repo.lastPaidBy, 'moi');
  });

  testWidgets("pendant l'envoi les boutons sont désactivés, puis l'erreur s'affiche", (tester) async {
    final repo = await _open(tester, cardiologue());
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
    expect(find.text(_take), findsNothing);
  });

  testWidgets("après un conflit, le planning montre le responsable posé par l'autre membre",
      (tester) async {
    final repo = await _open(tester, cardiologue());
    // L'autre membre a pris la tâche entre l'ouverture du détail et mon clic.
    repo.result = Result.ok([cardiologue(status: TaskStatus.prisEnCharge, assignedTo: 'profil-2')]);
    repo.updateError = const AppError(AppErrorCode.conflict, "Quelqu'un vient de la prendre.");

    await tester.tap(find.text(_take));
    await tester.pumpAndSettle();
    expect(find.text("Quelqu'un vient de la prendre."), findsOneWidget);
    expect(find.text(_take), findsNothing);

    Navigator.of(tester.element(find.text("Quelqu'un vient de la prendre."))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Pris en charge'), findsOneWidget);
  });
}
