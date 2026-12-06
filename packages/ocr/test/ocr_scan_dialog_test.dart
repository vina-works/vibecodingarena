import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeOcrRepo implements OcrRepository {
  Result<OcrResult> nextResult = const Result.ok(
    OcrResult(text: 'Atelier chant\n15/12/2026 14h30\nLieu : Salle des fêtes'),
  );

  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async => nextResult;
}

void main() {
  testWidgets(
      'choisit une image, extrait le texte, permet de le corriger et le retourne',
      (tester) async {
    final repo = _FakeOcrRepo();
    final ctrl = OcrController(OcrUseCases.fromRepository(repo));
    String? returned;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                returned = await showDialog<String>(
                  context: context,
                  builder: (_) => OcrScanDialog(
                    controller: ctrl,
                    pickImage: () async => const OcrImageInput(
                      bytes: [1, 2, 3],
                      fileName: 'affiche.png',
                      contentType: 'image/png',
                    ),
                  ),
                );
              },
              child: const Text('Ouvrir OCR'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ouvrir OCR'));
    await tester.pumpAndSettle();

    expect(find.text('Lire une affiche (OCR)'), findsOneWidget);

    await tester.tap(find.text('Choisir une image'));
    await tester.pumpAndSettle();

    expect(
      find.text('Atelier chant\n15/12/2026 14h30\nLieu : Salle des fêtes'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Texte extrait'),
      'Atelier chant modifié\n15/12/2026 14h30',
    );
    await tester.tap(find.text('Utiliser ce texte'));
    await tester.pumpAndSettle();

    expect(returned, 'Atelier chant modifié\n15/12/2026 14h30');
  });

  testWidgets('affiche l\'erreur retournée par le serveur OCR', (tester) async {
    final repo = _FakeOcrRepo()
      ..nextResult = const Result.err(
        AppError(AppErrorCode.validation, 'Image non reconnue.'),
      );
    final ctrl = OcrController(OcrUseCases.fromRepository(repo));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OcrScanDialog(
            controller: ctrl,
            pickImage: () async => const OcrImageInput(
              bytes: [1, 2, 3],
              fileName: 'bad.png',
              contentType: 'image/png',
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Choisir une image'));
    await tester.pumpAndSettle();

    expect(find.text('Image non reconnue.'), findsOneWidget);
  });
}
