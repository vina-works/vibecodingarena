import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/usecases/create_journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/list_ehpad_residents.dart';
import 'package:vca_journal/src/presentation/journal_dates.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

void main() {
  test('createJournalEntry refuse un contenu vide ou un résident absent',
      () async {
    final repo = FakeJournalRepository(const Result.ok([]));
    final create = makeCreateJournalEntry(repository: repo);

    final noResident = await create(
      ehpadId: 'ehpad-1',
      careRecipientId: ' ',
      content: 'Belle promenade',
    );
    expect(noResident.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation);

    final emptyContent = await create(
      ehpadId: 'ehpad-1',
      careRecipientId: 'cr-1',
      content: '   ',
    );
    expect(emptyContent.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation);
  });

  test('listEhpadResidents refuse un identifiant vide', () async {
    final repo = FakeJournalRepository(const Result.ok([]));
    final res = await makeListEhpadResidents(repository: repo)(ehpadId: '  ');
    expect(res.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation);
  });

  testWidgets('EhpadJournalPage charge les résidents et publie une nouvelle',
      (tester) async {
    final repo = FakeJournalRepository(
      const Result.ok([]),
      residents: const [
        EhpadResident(id: 'cr-1', fullName: 'Robert'),
        EhpadResident(id: 'cr-2', fullName: 'Simone'),
      ],
    );
    final controller =
        EhpadJournalController(JournalUseCases.fromRepository(repo));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EhpadJournalPage(
            ehpadId: 'ehpad-1',
            ehpadName: 'EHPAD des Ormes',
            controller: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Journal EHPAD : EHPAD des Ormes'), findsOneWidget);
    expect(find.text('Robert'), findsOneWidget);
    expect(find.text('Titre (optionnel)'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nouvelle du jour'),
      'Atelier peinture très apprécié ce matin',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Humeur (optionnel)'),
      'Joyeux',
    );
    await tester.tap(find.text('Publier dans le journal'));
    await tester.pumpAndSettle();

    expect(find.text('Atelier peinture très apprécié ce matin'), findsOneWidget);
    // Une nouvelle se présente par sa date, sans second libellé de date.
    expect(find.text(entryDateLabel(DateTime.now())), findsOneWidget);
    expect(find.text('Humeur : Joyeux'), findsOneWidget);
  });
}
