import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/domain/usecases/create_task.dart';
import 'package:vca_tasks/src/domain/usecases/list_tasks.dart';

import 'fake_task_repository.dart';

void main() {
  late FakeTaskRepository repo;

  Future<Object?> create({String careRecipientId = 'proche-1', String title = 'Cardiologue',
      TaskType? type = TaskType.rdv, DateTime? dueAt, String note = '', double? amount,
      String? me = 'moi', AppError? baseError}) async {
    repo = FakeTaskRepository(const Result.ok([]))..createError = baseError;
    final res = await makeCreateTask(repository: repo, currentUserId: () => me)(
        careRecipientId: careRecipientId, title: title, type: type, dueAt: dueAt, note: note, amount: amount);
    return res.when(ok: (t) => t, err: (e) => e);
  }

  // Le statut a_faire et l'absence de responsable viennent de la base : voir
  // le test de `taskInsertRow` dans supabase_task_repository_test.
  test('ajoute la tâche, champs rognés, au nom du profil connecté', () async {
    final due = DateTime.utc(2026, 12, 9, 14, 30);
    final task = await create(title: '  Cardiologue  ', dueAt: due, note: ' Carte vitale ') as Task;
    expect([task.careRecipientId, task.title, task.type, task.dueAt, task.note],
        ['proche-1', 'Cardiologue', TaskType.rdv, due, 'Carte vitale']);
    expect(repo.lastCreatedBy, 'moi');
    expect(((await create(title: 'a' * maxTitleLength)) as Task).title.length, maxTitleLength);
  });

  test("garde le montant d'une dépense, et l'ignore pour un autre type", () async {
    expect(((await create(type: TaskType.depense, amount: 12.5)) as Task).amount, 12.5);
    expect(((await create(type: TaskType.course, amount: 12.5)) as Task).amount, isNull);
  });

  test('refuse sans rien créer : titre vide ou trop long, type, proche, montant, connexion', () async {
    // Chaque appel prend un faux neuf : on lit ses ajouts juste après lui.
    for (final (call, expected) in [
      (() => create(title: '   '), emptyTitleError),
      (() => create(title: 'a' * (maxTitleLength + 1)), titleTooLongError),
      (() => create(type: null), missingTypeError),
      (() => create(careRecipientId: ' '), noCareRecipientError),
      (() => create(type: TaskType.depense, amount: double.nan), invalidAmountError),
      (() => create(type: TaskType.depense, amount: double.infinity), invalidAmountError),
      (() => create(type: TaskType.depense, amount: -5), invalidAmountError),
      (() => create(type: TaskType.depense, amount: 0), invalidAmountError),
      (() => create(type: TaskType.depense, amount: -0.01), invalidAmountError),
      (() => create(me: null), notSignedInToCreateError),
    ]) {
      expect([await call(), repo.creations], [expected, 0]);
    }
  });

  test("rend l'erreur de la base telle quelle", () async {
    const forbidden = AppError(AppErrorCode.forbidden, 'Refusé.');
    expect(await create(baseError: forbidden), forbidden);
  });

  test("lit un montant écrit à la française, et refuse ce qui n'est pas un nombre", () {
    Object? parse(String text) => parseAmount(text).when(ok: (a) => a, err: (e) => e);
    expect([parse(''), parse('  '), parse('12,50'), parse('1 234,5 €'), parse('8')],
        [null, null, 12.5, 1234.5, 8]);
    for (final text in ['douze', '12,5,0', '1e3', 'NaN', '12.', '-5', '-12,50', '0', '0,00']) {
      expect(parse(text), invalidAmountError, reason: text);
    }
  });
}
