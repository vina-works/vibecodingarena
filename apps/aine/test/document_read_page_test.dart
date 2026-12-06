import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/document_read_page.dart';
import 'package:vca_aine/theme.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeOcrRepository implements OcrRepository {
  Result<OcrResult> nextResult = const Result.ok(
    OcrResult(text: 'Menu de la semaine\nLundi : Soupe au potiron'),
  );

  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async =>
      nextResult;
}

void main() {
  Widget testable(Widget child) {
    return MaterialApp(
      theme: readableTheme(),
      builder: (context, c) => ReadableTextScale(child: c!),
      home: child,
    );
  }

  testWidgets(
    'affiche le titre Lire un document, le gros bouton de prise de vue et Fermer',
    (tester) async {
      final repo = _FakeOcrRepository();
      final controller = OcrController(OcrUseCases.fromRepository(repo));

      await tester.pumpWidget(
        testable(
          DocumentReadPage(controller: controller, pickImage: () async => null),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lire un document'), findsOneWidget);
      expect(find.text('Prendre une photo'), findsOneWidget);
      expect(find.text('Fermer'), findsOneWidget);
    },
  );

  testWidgets('une photo lue affiche le texte en grand avec Relire et Fermer', (
    tester,
  ) async {
    final repo = _FakeOcrRepository();
    final controller = OcrController(OcrUseCases.fromRepository(repo));
    const sampleText = 'Rendez-vous chez le docteur Martin le mardi 12 à 10h.';
    repo.nextResult = const Result.ok(OcrResult(text: sampleText));

    var pickedCount = 0;
    Future<OcrImageInput?> pickSample() async {
      pickedCount++;
      return const OcrImageInput(
        bytes: [1, 2, 3],
        fileName: 'courrier.jpg',
        contentType: 'image/jpeg',
      );
    }

    await tester.pumpWidget(
      testable(DocumentReadPage(controller: controller, pickImage: pickSample)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Prendre une photo'));
    await tester.pumpAndSettle();

    expect(pickedCount, 1);
    final textFinder = find.text(sampleText);
    expect(textFinder, findsOneWidget);

    final textWidget = tester.widget<Text>(textFinder);
    final fontSize = textWidget.style?.fontSize ?? 0;
    expect(fontSize, greaterThanOrEqualTo(24));

    expect(find.text('Relire'), findsOneWidget);
    expect(find.text('Fermer'), findsOneWidget);
  });

  testWidgets('une lecture en échec affiche la phrase et laisse réessayer', (
    tester,
  ) async {
    final repo = _FakeOcrRepository();
    final controller = OcrController(OcrUseCases.fromRepository(repo));
    repo.nextResult = const Result.err(
      AppError(AppErrorCode.validation, 'Image floue'),
    );

    var pickedCount = 0;
    Future<OcrImageInput?> pickSample() async {
      pickedCount++;
      return const OcrImageInput(
        bytes: [1, 2, 3],
        fileName: 'flou.jpg',
        contentType: 'image/jpeg',
      );
    }

    await tester.pumpWidget(
      testable(DocumentReadPage(controller: controller, pickImage: pickSample)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Prendre une photo'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        "Je n'ai pas réussi à lire ce document. Vérifie ta connexion, puis "
        'réessaie avec une photo plus nette.',
      ),
      findsOneWidget,
    );
    expect(find.text('Réessayer'), findsOneWidget);

    // Réessayer avec une image lisible
    repo.nextResult = const Result.ok(OcrResult(text: 'Courrier de la mairie'));
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(pickedCount, 2);
    expect(find.text('Courrier de la mairie'), findsOneWidget);
    expect(find.text('Relire'), findsOneWidget);
  });

  testWidgets(
    'une erreur réseau affiche le message sans trace technique et laisse réessayer',
    (tester) async {
      final repo = _FakeOcrRepository();
      final controller = OcrController(OcrUseCases.fromRepository(repo));
      repo.nextResult = const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Impossible de joindre le service OCR.',
        ),
      );

      await tester.pumpWidget(
        testable(
          DocumentReadPage(
            controller: controller,
            pickImage: () async => const OcrImageInput(
              bytes: [1, 2, 3],
              fileName: 'doc.jpg',
              contentType: 'image/jpeg',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          "Je n'ai pas réussi à lire ce document. Vérifie ta connexion, puis "
          'réessaie avec une photo plus nette.',
        ),
        findsOneWidget,
      );
      expect(find.text('Réessayer'), findsOneWidget);
    },
  );

  testWidgets(
    'annuler la prise de photo ne change rien et n\'affiche pas d\'erreur',
    (tester) async {
      final repo = _FakeOcrRepository();
      final controller = OcrController(OcrUseCases.fromRepository(repo));

      await tester.pumpWidget(
        testable(
          DocumentReadPage(controller: controller, pickImage: () async => null),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prendre une photo'));
      await tester.pumpAndSettle();

      expect(find.text('Prendre une photo'), findsOneWidget);
      expect(find.textContaining("Je n'ai pas réussi"), findsNothing);
    },
  );

  testWidgets('le bouton Relire reprend une photo et met à jour le texte', (
    tester,
  ) async {
    final repo = _FakeOcrRepository();
    final controller = OcrController(OcrUseCases.fromRepository(repo));
    repo.nextResult = const Result.ok(OcrResult(text: 'Premier texte'));

    var call = 0;
    Future<OcrImageInput?> pickSample() async {
      call++;
      return OcrImageInput(
        bytes: const [1, 2, 3],
        fileName: 'doc$call.jpg',
        contentType: 'image/jpeg',
      );
    }

    await tester.pumpWidget(
      testable(DocumentReadPage(controller: controller, pickImage: pickSample)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Prendre une photo'));
    await tester.pumpAndSettle();
    expect(find.text('Premier texte'), findsOneWidget);

    repo.nextResult = const Result.ok(OcrResult(text: 'Second texte'));
    await tester.tap(find.text('Relire'));
    await tester.pumpAndSettle();

    expect(call, 2);
    expect(find.text('Second texte'), findsOneWidget);
    expect(find.text('Premier texte'), findsNothing);
  });

  testWidgets('le bouton Fermer quitte l\'écran', (tester) async {
    final repo = _FakeOcrRepository();
    final controller = OcrController(OcrUseCases.fromRepository(repo));

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DocumentReadPage(
                    controller: controller,
                    pickImage: () async => null,
                  ),
                ),
              );
            },
            child: const Text('Ouvrir'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();

    expect(find.text('Lire un document'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    expect(find.text('Lire un document'), findsNothing);
    expect(find.text('Ouvrir'), findsOneWidget);
  });
}
