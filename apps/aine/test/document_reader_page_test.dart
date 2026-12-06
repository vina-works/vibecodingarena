import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/document_picker.dart';
import 'package:vca_aine/document_reader_page.dart';
import 'package:vca_aine/speech.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

const _photo = OcrImageInput(
  bytes: [1, 2, 3],
  fileName: 'courrier.jpg',
  contentType: 'image/jpeg',
);

class _FakePicker {
  _FakePicker({this.image = _photo});

  OcrImageInput? image;
  Object? failure;
  final asked = <DocumentImageSource>[];

  Future<OcrImageInput?> call(DocumentImageSource source) async {
    asked.add(source);
    final failure = this.failure;
    if (failure != null) throw failure;
    return image;
  }
}

class _FakeOcr {
  _FakeOcr(this.result);

  Result<OcrResult> result;
  Completer<Result<OcrResult>>? gate;
  final inputs = <OcrImageInput>[];

  Future<Result<OcrResult>> call(OcrImageInput input) {
    inputs.add(input);
    return gate?.future ?? Future.value(result);
  }
}

class _FakeSpeech implements SpeechSynthesizer {
  final spoken = <String>[];
  int stops = 0;
  AppError? speakError;
  Completer<Result<void>>? gate;

  @override
  Future<Result<void>> speak(String text) {
    spoken.add(text);
    final error = speakError;
    if (error != null) return Future.value(Result.err(error));
    return gate?.future ?? Future.value(const Result.ok(null));
  }

  @override
  Future<Result<void>> stop() async {
    stops++;
    return const Result.ok(null);
  }
}

const _text = 'Atelier peinture\nmardi à 15 h, salle des fêtes';

Future<void> _open(
  WidgetTester tester, {
  required _FakeOcr ocr,
  _FakePicker? picker,
  _FakeSpeech? speech,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSimoneTheme(taille: SimoneTaille.senior),
      home: DocumentReaderPage(
        extractText: ocr.call,
        pickImage: (picker ?? _FakePicker()).call,
        speech: speech ?? _FakeSpeech(),
      ),
    ),
  );
}

Future<void> _readPhoto(WidgetTester tester) async {
  await tester.tap(find.text('Prendre une photo'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('au départ, deux gros boutons proposent une photo', (
    tester,
  ) async {
    await _open(tester, ocr: _FakeOcr(const Result.ok(OcrResult(text: _text))));
    expect(find.text('Lire un document'), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Prendre une photo'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'Choisir une photo'),
      findsOneWidget,
    );
    final size = tester.getSize(
      find.widgetWithText(FilledButton, 'Prendre une photo'),
    );
    expect(size.height, greaterThanOrEqualTo(SimoneTaille.senior.cible));
  });

  testWidgets('la photo est lue puis le texte s\'affiche en très grand', (
    tester,
  ) async {
    final ocr = _FakeOcr(const Result.ok(OcrResult(text: _text)));
    final picker = _FakePicker();
    await _open(tester, ocr: ocr, picker: picker);

    await _readPhoto(tester);

    expect(picker.asked, [DocumentImageSource.camera]);
    expect(ocr.inputs.single.fileName, 'courrier.jpg');
    final shown = tester.widget<Text>(find.text(_text));
    expect(shown.style?.fontSize, greaterThanOrEqualTo(32));
    expect(find.text('Prendre une photo'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Écouter'), findsOneWidget);
    expect(find.text('Lire un autre document'), findsOneWidget);
  });

  testWidgets('Choisir une photo ouvre la galerie', (tester) async {
    final picker = _FakePicker();
    await _open(
      tester,
      ocr: _FakeOcr(const Result.ok(OcrResult(text: _text))),
      picker: picker,
    );
    await tester.tap(find.text('Choisir une photo'));
    await tester.pumpAndSettle();
    expect(picker.asked, [DocumentImageSource.gallery]);
    expect(find.text(_text), findsOneWidget);
  });

  testWidgets('sans photo choisie, rien n\'est envoyé et rien ne change', (
    tester,
  ) async {
    final ocr = _FakeOcr(const Result.ok(OcrResult(text: _text)));
    await _open(tester, ocr: ocr, picker: _FakePicker(image: null));
    await _readPhoto(tester);
    expect(ocr.inputs, isEmpty);
    expect(find.text('Prendre une photo'), findsOneWidget);
  });

  testWidgets('pendant la lecture, une phrase l\'annonce', (tester) async {
    final ocr = _FakeOcr(const Result.ok(OcrResult(text: _text)))
      ..gate = Completer();
    await _open(tester, ocr: ocr);
    await tester.tap(find.text('Prendre une photo'));
    await tester.pump();
    expect(find.text('Lecture du document en cours...'), findsOneWidget);
    expect(find.text('Prendre une photo'), findsNothing);

    ocr.gate!.complete(const Result.ok(OcrResult(text: _text)));
    await tester.pumpAndSettle();
    expect(find.text(_text), findsOneWidget);
  });

  testWidgets('un document illisible : une nouvelle photo, pas la même', (
    tester,
  ) async {
    final ocr = _FakeOcr(
      const Result.err(
        AppError(
          AppErrorCode.validation,
          "Aucun texte n'a été reconnu sur cette image.",
        ),
      ),
    );
    final picker = _FakePicker();
    await _open(tester, ocr: ocr, picker: picker);
    await _readPhoto(tester);

    expect(find.textContaining('Reprenez la photo'), findsOneWidget);
    // Jamais la phrase du service, écrite au tutoiement.
    expect(find.textContaining('reconnu'), findsNothing);
    // Relire la même photo floue redonnerait la même erreur.
    expect(find.text('Réessayer'), findsNothing);

    ocr.result = const Result.ok(OcrResult(text: _text));
    await tester.tap(find.text('Reprendre la photo'));
    await tester.pumpAndSettle();
    expect(picker.asked, [
      DocumentImageSource.camera,
      DocumentImageSource.camera,
    ]);
    expect(ocr.inputs, hasLength(2));
    expect(find.text(_text), findsOneWidget);
    expect(find.textContaining('Reprenez la photo'), findsNothing);
  });

  testWidgets('un service injoignable : Réessayer relit la même photo', (
    tester,
  ) async {
    final ocr = _FakeOcr(
      const Result.err(AppError(AppErrorCode.unexpected, 'Panne.')),
    );
    final picker = _FakePicker();
    await _open(tester, ocr: ocr, picker: picker);
    await _readPhoto(tester);
    expect(find.text('Reprendre la photo'), findsNothing);

    ocr.result = const Result.ok(OcrResult(text: _text));
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(ocr.inputs, hasLength(2));
    expect(picker.asked, hasLength(1), reason: 'la même photo est relue');
    expect(find.text(_text), findsOneWidget);
  });

  testWidgets(
    'un service injoignable : phrase sur la connexion, sans planter',
    (tester) async {
      final ocr = _FakeOcr(
        const Result.err(
          AppError(
            AppErrorCode.unexpected,
            'Impossible de joindre le service OCR.',
          ),
        ),
      );
      await _open(tester, ocr: ocr);
      await _readPhoto(tester);

      expect(find.textContaining('connexion'), findsOneWidget);
      expect(find.textContaining('OCR'), findsNothing);
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.text('Choisir une autre photo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('après une erreur, une autre photo repart de zéro', (
    tester,
  ) async {
    final ocr = _FakeOcr(
      const Result.err(AppError(AppErrorCode.unexpected, 'Panne.')),
    );
    await _open(tester, ocr: ocr);
    await _readPhoto(tester);

    await tester.tap(find.text('Choisir une autre photo'));
    await tester.pumpAndSettle();
    expect(find.text('Prendre une photo'), findsOneWidget);
    expect(find.textContaining('connexion'), findsNothing);
  });

  testWidgets('un appareil photo inaccessible est expliqué', (tester) async {
    final picker = _FakePicker()..failure = StateError('camera_access_denied');
    final ocr = _FakeOcr(const Result.ok(OcrResult(text: _text)));
    await _open(tester, ocr: ocr, picker: picker);
    await _readPhoto(tester);

    expect(find.textContaining("n'a pas pu s'ouvrir"), findsOneWidget);
    expect(find.text('Prendre une photo'), findsOneWidget);
    expect(ocr.inputs, isEmpty);
  });

  testWidgets('Écouter lit le texte à voix haute, puis Réécouter', (
    tester,
  ) async {
    final speech = _FakeSpeech()..gate = Completer();
    await _open(
      tester,
      ocr: _FakeOcr(const Result.ok(OcrResult(text: _text))),
      speech: speech,
    );
    await _readPhoto(tester);

    await tester.tap(find.text('Écouter'));
    await tester.pump();
    expect(speech.spoken, [_text]);
    expect(find.text('Arrêter'), findsOneWidget);

    speech.gate!.complete(const Result.ok(null));
    await tester.pumpAndSettle();
    expect(find.text('Réécouter'), findsOneWidget);
  });

  testWidgets('Arrêter interrompt la lecture', (tester) async {
    final speech = _FakeSpeech()..gate = Completer();
    await _open(
      tester,
      ocr: _FakeOcr(const Result.ok(OcrResult(text: _text))),
      speech: speech,
    );
    await _readPhoto(tester);
    await tester.tap(find.text('Écouter'));
    await tester.pump();

    await tester.tap(find.text('Arrêter'));
    await tester.pump();
    expect(speech.stops, 1);
    expect(find.text('Réécouter'), findsOneWidget);
  });

  testWidgets(
    'une voix en panne : phrase au vouvoiement, texte toujours lisible',
    (tester) async {
      final speech = _FakeSpeech()
        ..speakError = const AppError(AppErrorCode.unexpected, 'Panne voix.');
      await _open(
        tester,
        ocr: _FakeOcr(const Result.ok(OcrResult(text: _text))),
        speech: speech,
      );
      await _readPhoto(tester);
      await tester.tap(find.text('Écouter'));
      await tester.pumpAndSettle();

      expect(find.textContaining('à voix haute'), findsOneWidget);
      expect(find.text('Panne voix.'), findsNothing);
      expect(find.text(_text), findsOneWidget);
      expect(find.text('Écouter'), findsOneWidget);
    },
  );

  testWidgets('Lire un autre document arrête la voix et revient au choix', (
    tester,
  ) async {
    final speech = _FakeSpeech()..gate = Completer();
    await _open(
      tester,
      ocr: _FakeOcr(const Result.ok(OcrResult(text: _text))),
      speech: speech,
    );
    await _readPhoto(tester);
    await tester.tap(find.text('Écouter'));
    await tester.pump();
    await tester.tap(find.text('Lire un autre document'));
    await tester.pumpAndSettle();

    expect(find.text('Prendre une photo'), findsOneWidget);
    expect(find.text(_text), findsNothing);
    expect(speech.stops, 1);
  });

  testWidgets('quitter la page arrête la voix', (tester) async {
    final speech = _FakeSpeech()..gate = Completer();
    await _open(
      tester,
      ocr: _FakeOcr(const Result.ok(OcrResult(text: _text))),
      speech: speech,
    );
    await _readPhoto(tester);
    await tester.tap(find.text('Écouter'));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    expect(speech.stops, 1);
  });

  testWidgets('petit écran : un long texte défile, les boutons restent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final long = List.generate(30, (i) => 'Ligne $i du courrier').join('\n');
    await _open(tester, ocr: _FakeOcr(Result.ok(OcrResult(text: long))));
    await _readPhoto(tester);

    final listen = tester.getRect(find.widgetWithText(FilledButton, 'Écouter'));
    expect(listen.bottom, lessThanOrEqualTo(568));
    expect(tester.takeException(), isNull);
  });
}
