import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/domain/usecases/add_proposals.dart';
import 'package:vca_dictation/src/domain/usecases/extract_proposals_from_text.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeOcrRepository implements OcrRepository {
  OcrImageInput? lastInput;
  Result<OcrResult> result = const Result.ok(
    OcrResult(text: 'Ordonnance Dr Martin\n12/12/2026'),
  );

  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async {
    lastInput = input;
    return result;
  }
}

class _FakePicker {
  final calls = <DocumentImageSource>[];
  OcrImageInput? nextImage = const OcrImageInput(
    bytes: [1, 2, 3],
    fileName: 'ordonnance.jpg',
    contentType: 'image/jpeg',
  );

  Future<OcrImageInput?> pick(DocumentImageSource source) async {
    calls.add(source);
    return nextImage;
  }
}

class _FakeExtract {
  final calls = <(String, String)>[];
  Completer<Result<Proposals>>? answer;
  Result<Proposals> nextResult = Result.ok(
    Proposals(
      tasks: const [
        ProposedTask(title: 'Dentiste', type: ProposedTaskType.rdv),
      ],
      expenses: [ProposedExpense(title: 'Taxi', amount: 12.5)],
    ),
  );

  Future<Result<Proposals>> call({
    required String careRecipientId,
    required String text,
  }) async {
    calls.add((careRecipientId, text));
    if (answer != null) {
      return answer!.future;
    }
    return nextResult;
  }
}

class _FakeAdd {
  final calls = <Proposals>[];

  Future<Result<ProposalsAdding>> call({
    required String careRecipientId,
    required Proposals proposals,
  }) async {
    calls.add(proposals);
    return Result.ok(
      ProposalsAdding(
        addedCount: proposals.tasks.length + proposals.expenses.length,
        remaining: const Proposals(tasks: [], expenses: []),
      ),
    );
  }
}

Widget _page({
  required OcrController ocrController,
  required _FakePicker picker,
  required _FakeExtract extract,
  required _FakeAdd add,
  String careRecipientId = 'proche-1',
}) => MaterialApp(
  home: DocumentScanPage(
    careRecipientId: careRecipientId,
    ocrController: ocrController,
    pickDocument: picker.pick,
    extractProposals: extract.call,
    addProposals: add.call,
  ),
);

void main() {
  testWidgets(
    'parcours caméra : photo, extrait, correction puis enregistrement',
    (tester) async {
      final ocrRepo = _FakeOcrRepository();
      final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
      final picker = _FakePicker();
      final extract = _FakeExtract();
      final add = _FakeAdd();

      await tester.pumpWidget(
        _page(
          ocrController: ocrController,
          picker: picker,
          extract: extract,
          add: add,
        ),
      );

      expect(find.text('Prendre une photo'), findsOneWidget);
      expect(find.text('Choisir un document'), findsOneWidget);

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();

      expect(find.text('Lire un document (OCR)'), findsOneWidget);

      await tester.tap(find.text('Prendre la photo'));
      await tester.pumpAndSettle();

      expect(find.text('Ordonnance Dr Martin\n12/12/2026'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Ordonnance Dr Martin\n12/12/2026'),
        'Ordonnance Dr Martin modifiée\n12/12/2026',
      );
      await tester.tap(find.text('Utiliser ce texte'));
      await tester.pumpAndSettle();

      expect(extract.calls, [
        ('proche-1', 'Ordonnance Dr Martin modifiée\n12/12/2026'),
      ]);
      expect(picker.calls, [DocumentImageSource.camera]);

      expect(find.widgetWithText(TextField, 'Dentiste'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Taxi'), findsOneWidget);
      expect(add.calls, isEmpty);

      final save = find.widgetWithText(FilledButton, 'Enregistrer');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(add.calls, hasLength(1));
    },
  );

  testWidgets(
    'parcours galerie : ouvre la boîte avec le libellé Choisir une image',
    (tester) async {
      final ocrRepo = _FakeOcrRepository();
      final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
      final picker = _FakePicker();
      final extract = _FakeExtract();
      final add = _FakeAdd();

      await tester.pumpWidget(
        _page(
          ocrController: ocrController,
          picker: picker,
          extract: extract,
          add: add,
        ),
      );

      await tester.tap(find.text('Choisir un document'));
      await tester.pumpAndSettle();

      expect(find.text('Choisir une image'), findsOneWidget);

      await tester.tap(find.text('Choisir une image'));
      await tester.pumpAndSettle();

      expect(picker.calls, [DocumentImageSource.gallery]);
    },
  );

  testWidgets(
    'échec d\'extraction : affiche l\'erreur en phrase, puis Réessayer renvoie le texte',
    (tester) async {
      final ocrRepo = _FakeOcrRepository();
      final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
      final picker = _FakePicker();
      final extract = _FakeExtract()
        ..nextResult = const Result.err(
          AppError(
            AppErrorCode.unexpected,
            "Le document n'a pas pu être analysé.",
          ),
        );
      final add = _FakeAdd();

      await tester.pumpWidget(
        _page(
          ocrController: ocrController,
          picker: picker,
          extract: extract,
          add: add,
        ),
      );

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prendre la photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Utiliser ce texte'));
      await tester.pumpAndSettle();

      expect(find.text("Le document n'a pas pu être analysé."), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Dentiste'), findsNothing);

      extract.nextResult = Result.ok(
        Proposals(
          tasks: const [
            ProposedTask(title: 'Dentiste', type: ProposedTaskType.rdv),
          ],
          expenses: [ProposedExpense(title: 'Taxi', amount: 12.5)],
        ),
      );

      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();

      expect(extract.calls, hasLength(2));
      expect(extract.calls.last, (
        'proche-1',
        'Ordonnance Dr Martin\n12/12/2026',
      ));
      expect(find.widgetWithText(TextField, 'Dentiste'), findsOneWidget);
    },
  );

  testWidgets(
    'une erreur d\'extraction permet de reprendre un autre document',
    (tester) async {
      final ocrRepo = _FakeOcrRepository();
      final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
      final picker = _FakePicker();
      final extract = _FakeExtract()
        ..nextResult = const Result.err(documentTextTooLongError);
      final add = _FakeAdd();

      await tester.pumpWidget(
        _page(
          ocrController: ocrController,
          picker: picker,
          extract: extract,
          add: add,
        ),
      );

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prendre la photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Utiliser ce texte'));
      await tester.pumpAndSettle();

      expect(find.text(documentTextTooLongError.message), findsOneWidget);
      final otherDoc = find.text('Choisir un autre document');
      expect(otherDoc, findsOneWidget);

      await tester.ensureVisible(otherDoc);
      await tester.tap(otherDoc);
      await tester.pumpAndSettle();

      expect(find.text('Prendre une photo'), findsOneWidget);
      expect(find.text('Choisir un document'), findsOneWidget);
      expect(find.text(documentTextTooLongError.message), findsNothing);
      expect(extract.calls, hasLength(1));
    },
  );

  testWidgets('aucune proposition : affiche le message et cache Enregistrer', (
    tester,
  ) async {
    final ocrRepo = _FakeOcrRepository();
    final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
    final picker = _FakePicker();
    final extract = _FakeExtract()
      ..nextResult = const Result.ok(Proposals(tasks: [], expenses: []));
    final add = _FakeAdd();

    await tester.pumpWidget(
      _page(
        ocrController: ocrController,
        picker: picker,
        extract: extract,
        add: add,
      ),
    );

    await tester.tap(find.text('Prendre une photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prendre la photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Utiliser ce texte'));
    await tester.pumpAndSettle();

    expect(
      find.text('Je n\'ai trouvé ni tâche ni dépense dans ce document.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Enregistrer'), findsNothing);
  });

  testWidgets(
    'annulation de la boîte OCR : pickImage rend null, reste sur l\'introduction sans appel',
    (tester) async {
      final ocrRepo = _FakeOcrRepository();
      final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
      final picker = _FakePicker()..nextImage = null;
      final extract = _FakeExtract();
      final add = _FakeAdd();

      await tester.pumpWidget(
        _page(
          ocrController: ocrController,
          picker: picker,
          extract: extract,
          add: add,
        ),
      );

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prendre la photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();

      expect(find.text('Prendre une photo'), findsOneWidget);
      expect(find.text('Choisir un document'), findsOneWidget);
      expect(extract.calls, isEmpty);
    },
  );

  testWidgets(
    'pendant la recherche, l\'écran annonce le traitement et ne propose aucun bouton',
    (tester) async {
      final ocrRepo = _FakeOcrRepository();
      final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
      final picker = _FakePicker();
      final extract = _FakeExtract();
      final add = _FakeAdd();

      await tester.pumpWidget(
        _page(
          ocrController: ocrController,
          picker: picker,
          extract: extract,
          add: add,
        ),
      );

      extract.answer = Completer();

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prendre la photo'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Utiliser ce texte'));
      await tester.pump();

      expect(
        find.text('Je cherche les tâches et les dépenses du document.'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Enregistrer'), findsNothing);
      expect(
        find.widgetWithText(FilledButton, 'Prendre une photo'),
        findsNothing,
      );
      expect(find.text('Prendre une photo'), findsNothing);

      extract.answer!.complete(extract.nextResult);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Dentiste'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Taxi'), findsOneWidget);
      expect(extract.calls, hasLength(1));
    },
  );

  testWidgets(
    'Choisir un autre document revient à l\'introduction sans nouvel appel',
    (tester) async {
      final ocrRepo = _FakeOcrRepository();
      final ocrController = OcrController(OcrUseCases.fromRepository(ocrRepo));
      final picker = _FakePicker();
      final extract = _FakeExtract();
      final add = _FakeAdd();

      await tester.pumpWidget(
        _page(
          ocrController: ocrController,
          picker: picker,
          extract: extract,
          add: add,
        ),
      );

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prendre la photo'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Utiliser ce texte'));
      await tester.pumpAndSettle();

      final otherDoc = find.text('Choisir un autre document');
      await tester.scrollUntilVisible(
        otherDoc,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(otherDoc);
      await tester.pumpAndSettle();

      expect(find.text('Prendre une photo'), findsOneWidget);
      expect(find.text('Choisir un document'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Dentiste'), findsNothing);
      expect(extract.calls, hasLength(1));
      expect(add.calls, isEmpty);
    },
  );
}
