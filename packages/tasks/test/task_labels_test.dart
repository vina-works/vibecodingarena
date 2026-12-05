import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/domain/entities/payer.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/presentation/task_labels.dart';

Task _task({String? assignedTo, String? assigneeName}) => Task(
      id: 't-1',
      careRecipientId: 'proche-1',
      title: 'Cardiologue',
      type: TaskType.rdv,
      dueAt: null,
      assignedTo: assignedTo,
      assigneeName: assigneeName,
    );

void main() {
  group('assigneeLabel', () {
    test('sans responsable', () {
      expect(assigneeLabel(_task(), currentUserId: 'moi'), "Personne pour l'instant");
      expect(assigneeLabel(_task(), currentUserId: null), "Personne pour l'instant");
    });

    test('quand le responsable est le profil connecté', () {
      expect(
        assigneeLabel(_task(assignedTo: 'moi', assigneeName: 'Alice'), currentUserId: 'moi'),
        'Toi',
      );
    });

    test('un autre membre dont le pseudo se lit', () {
      expect(
        assigneeLabel(_task(assignedTo: 'profil-2', assigneeName: ' Bob '), currentUserId: 'moi'),
        'Bob',
      );
    });

    test("un autre membre sans pseudo lisible, jamais l'identifiant", () {
      for (final name in [null, '', '  ']) {
        final label =
            assigneeLabel(_task(assignedTo: 'profil-2', assigneeName: name), currentUserId: 'moi');
        expect(label, 'Un membre du cercle');
      }
      expect(
        assigneeLabel(_task(assignedTo: 'profil-2'), currentUserId: null),
        'Un membre du cercle',
      );
    });
  });

  group('payerLabel', () {
    Task expense({String? paidBy, String? payerName}) => Task(
          id: 't-2',
          careRecipientId: 'proche-1',
          title: 'Pharmacie',
          type: TaskType.depense,
          dueAt: null,
          paidBy: paidBy,
          payerName: payerName,
        );

    test('sans payeur, moi, un membre nommé, un membre sans pseudo lisible', () {
      expect(payerLabel(expense(), currentUserId: 'moi'), 'Pas encore désigné');
      expect(payerLabel(expense(paidBy: 'moi', payerName: 'Alice'), currentUserId: 'moi'), 'Toi');
      expect(payerLabel(expense(paidBy: 'profil-2', payerName: ' Bob '), currentUserId: 'moi'), 'Bob');
      expect(payerLabel(expense(paidBy: 'profil-2', payerName: ' '), currentUserId: 'moi'),
          'Un membre du cercle');
    });

    test('un payeur proposé suit les mêmes règles, jamais son identifiant', () {
      expect(payerChoiceLabel(const Payer(profileId: 'moi'), currentUserId: 'moi'), 'Toi');
      expect(payerChoiceLabel(const Payer(profileId: 'p', displayName: 'Mia'), currentUserId: 'moi'),
          'Mia');
      expect(payerChoiceLabel(const Payer(profileId: 'p'), currentUserId: 'moi'),
          'Un membre du cercle');
    });
  });
}
