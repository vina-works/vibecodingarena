import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/usecases/create_journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/list_ehpad_residents.dart';
import 'package:vca_journal/src/presentation/journal_dates.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

class FakeOcrRepository implements OcrRepository {
  FakeOcrRepository({this.result});

  Result<OcrResult>? result;

  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async =>
      result ??
      const Result.ok(
        OcrResult(text: 'Atelier mémoire ce matin avec les résidents.'),
      );
}

void main() {
  test(
    'createJournalEntry refuse un contenu vide ou un résident absent',
    () async {
      final repo = FakeJournalRepository(const Result.ok([]));
      final create = makeCreateJournalEntry(repository: repo);

      final noResident = await create(
        ehpadId: 'ehpad-1',
        careRecipientId: ' ',
        content: 'Belle promenade',
      );
      expect(
        noResident.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation,
      );

      final emptyContent = await create(
        ehpadId: 'ehpad-1',
        careRecipientId: 'cr-1',
        content: '   ',
      );
      expect(
        emptyContent.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation,
      );
    },
  );

  test('listEhpadResidents refuse un identifiant vide', () async {
    final repo = FakeJournalRepository(const Result.ok([]));
    final res = await makeListEhpadResidents(repository: repo)(ehpadId: '  ');
    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );
  });

  testWidgets('EhpadJournalPage charge les résidents et publie une nouvelle', (
    tester,
  ) async {
    final repo = FakeJournalRepository(
      const Result.ok([]),
      residents: const [
        EhpadResident(id: 'cr-1', fullName: 'Robert'),
        EhpadResident(id: 'cr-2', fullName: 'Simone'),
      ],
    );
    final controller = EhpadJournalController(
      JournalUseCases.fromRepository(repo),
    );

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

    expect(
      find.text('Atelier peinture très apprécié ce matin'),
      findsOneWidget,
    );
    // Une nouvelle se présente par sa date, sans second libellé de date.
    expect(find.text(entryDateLabel(DateTime.now())), findsOneWidget);
    expect(find.text('Humeur : Joyeux'), findsOneWidget);
  });

  testWidgets(
    'bouton Lire un document (OCR) absent quand ocrController est null',
    (tester) async {
      final repo = FakeJournalRepository(
        const Result.ok([]),
        residents: const [EhpadResident(id: 'cr-1', fullName: 'Robert')],
      );
      final controller = EhpadJournalController(
        JournalUseCases.fromRepository(repo),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EhpadJournalPage(
              ehpadId: 'ehpad-1',
              ehpadName: 'EHPAD des Ormes',
              controller: controller,
              ocrController: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lire un document (OCR)'), findsNothing);
    },
  );

  testWidgets(
    'bouton Lire un document (OCR) présent quand ocrController est fourni',
    (tester) async {
      final repo = FakeJournalRepository(
        const Result.ok([]),
        residents: const [EhpadResident(id: 'cr-1', fullName: 'Robert')],
      );
      final controller = EhpadJournalController(
        JournalUseCases.fromRepository(repo),
      );
      final ocrRepo = FakeOcrRepository();
      final ocrCtrl = OcrController(OcrUseCases.fromRepository(ocrRepo));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EhpadJournalPage(
              ehpadId: 'ehpad-1',
              ehpadName: 'EHPAD des Ormes',
              controller: controller,
              ocrController: ocrCtrl,
              pickOcrImage: () async => const OcrImageInput(
                bytes: [1, 2, 3],
                fileName: 'note.png',
                contentType: 'image/png',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lire un document (OCR)'), findsOneWidget);
    },
  );

  testWidgets(
    'scan OCR réussi insère le texte extrait dans le champ Nouvelle du jour',
    (tester) async {
      final repo = FakeJournalRepository(
        const Result.ok([]),
        residents: const [EhpadResident(id: 'cr-1', fullName: 'Robert')],
      );
      final controller = EhpadJournalController(
        JournalUseCases.fromRepository(repo),
      );
      final ocrRepo = FakeOcrRepository(
        result: const Result.ok(
          OcrResult(text: 'Atelier mémoire ce matin avec les résidents.'),
        ),
      );
      final ocrCtrl = OcrController(OcrUseCases.fromRepository(ocrRepo));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EhpadJournalPage(
              ehpadId: 'ehpad-1',
              ehpadName: 'EHPAD des Ormes',
              controller: controller,
              ocrController: ocrCtrl,
              pickOcrImage: () async => const OcrImageInput(
                bytes: [1, 2, 3],
                fileName: 'note.png',
                contentType: 'image/png',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lire un document (OCR)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choisir une image'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Utiliser ce texte'));
      await tester.pumpAndSettle();

      final textField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Nouvelle du jour'),
      );
      expect(
        textField.controller?.text,
        'Atelier mémoire ce matin avec les résidents.',
      );
    },
  );

  testWidgets('scan OCR conserve le texte existant avec une ligne vide', (
    tester,
  ) async {
    final repo = FakeJournalRepository(
      const Result.ok([]),
      residents: const [EhpadResident(id: 'cr-1', fullName: 'Robert')],
    );
    final controller = EhpadJournalController(
      JournalUseCases.fromRepository(repo),
    );
    final ocrRepo = FakeOcrRepository(
      result: const Result.ok(
        OcrResult(text: 'Texte extrait depuis le document.'),
      ),
    );
    final ocrCtrl = OcrController(OcrUseCases.fromRepository(ocrRepo));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EhpadJournalPage(
            ehpadId: 'ehpad-1',
            ehpadName: 'EHPAD des Ormes',
            controller: controller,
            ocrController: ocrCtrl,
            pickOcrImage: () async => const OcrImageInput(
              bytes: [1, 2, 3],
              fileName: 'note.png',
              contentType: 'image/png',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nouvelle du jour'),
      'Note précédente.',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lire un document (OCR)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choisir une image'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Utiliser ce texte'));
    await tester.pumpAndSettle();

    final textField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Nouvelle du jour'),
    );
    expect(
      textField.controller?.text,
      'Note précédente.\n\nTexte extrait depuis le document.',
    );
  });

  testWidgets(
    'échec de lecture OCR affiche une phrase en français et laisse le champ intact',
    (tester) async {
      final repo = FakeJournalRepository(
        const Result.ok([]),
        residents: const [EhpadResident(id: 'cr-1', fullName: 'Robert')],
      );
      final controller = EhpadJournalController(
        JournalUseCases.fromRepository(repo),
      );
      final ocrRepo = FakeOcrRepository(
        result: const Result.err(
          AppError(
            AppErrorCode.unexpected,
            'Impossible de joindre le serveur OCR.',
          ),
        ),
      );
      final ocrCtrl = OcrController(OcrUseCases.fromRepository(ocrRepo));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EhpadJournalPage(
              ehpadId: 'ehpad-1',
              ehpadName: 'EHPAD des Ormes',
              controller: controller,
              ocrController: ocrCtrl,
              pickOcrImage: () async => const OcrImageInput(
                bytes: [1, 2, 3],
                fileName: 'bad.png',
                contentType: 'image/png',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Nouvelle du jour'),
        'Texte initial conservé.',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lire un document (OCR)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choisir une image'));
      await tester.pumpAndSettle();

      expect(
        find.text('Impossible de joindre le serveur OCR.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();

      final textField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Nouvelle du jour'),
      );
      expect(textField.controller?.text, 'Texte initial conservé.');
    },
  );
}
