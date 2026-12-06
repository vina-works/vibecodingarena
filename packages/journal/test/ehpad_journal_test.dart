import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/src/domain/usecases/create_journal_entry.dart';
import 'package:vca_journal/src/domain/usecases/list_ehpad_residents.dart';
import 'package:vca_journal/src/presentation/journal_dates.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_journal_repository.dart';

class _FakeJournalRecorder implements AudioRecorder {
  Result<void> startResult = const Result.ok(null);
  StreamController<Uint8List>? _controller;

  @override
  Stream<Uint8List> get audio => _controller?.stream ?? const Stream.empty();

  @override
  Future<Result<void>> start() async {
    if (startResult is Ok<void>) {
      _controller = StreamController<Uint8List>.broadcast();
    }
    return startResult;
  }

  @override
  Future<void> stop() async {
    await _controller?.close();
    _controller = null;
  }
}

class _FakeJournalTranscriber implements Transcriber {
  Completer<Result<String>>? pending;
  void Function(String text)? onPartialCallback;

  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async {
    onPartialCallback = onPartial;
    if (pending != null) return pending!.future;
    await audio.drain<void>();
    return const Result.ok('');
  }
}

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
    expect(find.text('Dicter'), findsNothing);
  });

  testWidgets('EhpadJournalPage permet de dicter une nouvelle sans publier automatiquement',
      (tester) async {
    final repo = FakeJournalRepository(
      const Result.ok([]),
      residents: const [EhpadResident(id: 'cr-1', fullName: 'Robert')],
    );
    final controller =
        EhpadJournalController(JournalUseCases.fromRepository(repo));
    final recorder = _FakeJournalRecorder();
    final transcriber = _FakeJournalTranscriber()
      ..pending = Completer<Result<String>>();
    final dictation = TextDictationController(
      recorder: recorder,
      transcribe: makeTranscribeText(transcriber: transcriber),
    );
    addTearDown(dictation.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EhpadJournalPage(
            ehpadId: 'ehpad-1',
            ehpadName: 'EHPAD des Ormes',
            controller: controller,
            dictation: dictation,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dicter'), findsOneWidget);
    await tester.tap(find.text('Dicter'));
    await tester.pump();

    transcriber.onPartialCallback?.call('Promenade au parc');
    await tester.pump();
    expect(find.text('Promenade au parc'), findsOneWidget);

    await tester.tap(find.text('Arrêter la dictée'));
    await tester.pump();
    transcriber.pending!.complete(const Result.ok('Promenade au parc ce matin.'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Nouvelle du jour'),
    );
    expect(field.controller?.text, 'Promenade au parc ce matin.');
    expect(controller.entries, isEmpty);
  });

  testWidgets('EhpadJournalPage affiche une erreur micro sans bloquer la saisie',
      (tester) async {
    final repo = FakeJournalRepository(
      const Result.ok([]),
      residents: const [EhpadResident(id: 'cr-1', fullName: 'Robert')],
    );
    final controller =
        EhpadJournalController(JournalUseCases.fromRepository(repo));
    final recorder = _FakeJournalRecorder()
      ..startResult = const Result.err(
        AppError(AppErrorCode.forbidden, 'Micro refusé.'),
      );
    final dictation = TextDictationController(
      recorder: recorder,
      transcribe: makeTranscribeText(transcriber: _FakeJournalTranscriber()),
    );
    addTearDown(dictation.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EhpadJournalPage(
            ehpadId: 'ehpad-1',
            ehpadName: 'EHPAD des Ormes',
            controller: controller,
            dictation: dictation,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dicter'));
    await tester.pumpAndSettle();
    expect(find.text('Micro refusé.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nouvelle du jour'),
      'Saisie manuelle possible',
    );
    await tester.tap(find.text('Publier dans le journal'));
    await tester.pumpAndSettle();
    expect(find.text('Saisie manuelle possible'), findsOneWidget);
  });

  testWidgets('EhpadJournalPage affiche les portraits ou initiales des résidents',
      (tester) async {
    final repo = FakeJournalRepository(
      const Result.ok([]),
      residents: const [
        EhpadResident(
          id: 'cr-1',
          fullName: 'Robert',
          photoPath: 'cr-1/photo.jpg',
          photoUrl: 'https://storage.test/robert.jpg',
        ),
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

    expect(tester.takeException(), isNull);
    expect(find.byType(CircleAvatar), findsWidgets);
    expect(find.byType(Image), findsOneWidget);

    await controller.selectResident('cr-2');
    await tester.pumpAndSettle();
    expect(find.text('S'), findsWidgets);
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
