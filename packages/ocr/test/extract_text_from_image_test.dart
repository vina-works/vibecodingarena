import 'package:flutter_test/flutter_test.dart';
import 'package:vca_ocr/src/domain/entities/ocr_document.dart';
import 'package:vca_ocr/src/domain/repositories/ocr_repository.dart';
import 'package:vca_ocr/src/domain/usecases/extract_text_from_image.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeOcrRepository implements OcrRepository {
  int calls = 0;
  OcrImageInput? lastInput;
  Result<OcrResult> nextResult =
      const Result.ok(OcrResult(text: 'Atelier peinture'));

  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async {
    calls++;
    lastInput = input;
    return nextResult;
  }
}

AppErrorCode? _errorCode<T>(Result<T> res) =>
    res.when(ok: (_) => null, err: (e) => e.code);

void main() {
  test('refuse une image vide sans appeler le repository', () async {
    final repo = _FakeOcrRepository();
    final extract = makeExtractTextFromImage(repository: repo);

    final res = await extract(
      const OcrImageInput(
        bytes: [],
        fileName: 'affiche.png',
        contentType: 'image/png',
      ),
    );

    expect(_errorCode(res), AppErrorCode.validation);
    expect(repo.calls, 0);
  });

  test('refuse un nom de fichier vide sans appeler le repository', () async {
    final repo = _FakeOcrRepository();
    final extract = makeExtractTextFromImage(repository: repo);

    final res = await extract(
      const OcrImageInput(
        bytes: [1, 2, 3],
        fileName: '   ',
        contentType: 'image/png',
      ),
    );

    expect(_errorCode(res), AppErrorCode.validation);
    expect(repo.calls, 0);
  });

  test('refuse une image dépassant 20 Mio sans appeler le repository', () async {
    final repo = _FakeOcrRepository();
    final extract = makeExtractTextFromImage(repository: repo);
    final tooBig = List<int>.filled(maxOcrUploadBytes + 1, 7);

    final res = await extract(
      OcrImageInput(
        bytes: tooBig,
        fileName: 'poster.jpg',
        contentType: 'image/jpeg',
      ),
    );

    expect(_errorCode(res), AppErrorCode.validation);
    expect(repo.calls, 0);
  });

  test('nettoie le nom de fichier, délègue et propage le résultat ou l\'erreur',
      () async {
    final repo = _FakeOcrRepository();
    final extract = makeExtractTextFromImage(repository: repo);

    final okRes = await extract(
      const OcrImageInput(
        bytes: [10, 20, 30],
        fileName: '  affiche.png  ',
        contentType: 'image/png',
      ),
    );
    expect(repo.calls, 1);
    expect(repo.lastInput?.fileName, 'affiche.png');
    expect(okRes.when(ok: (r) => r.text, err: (_) => null), 'Atelier peinture');

    repo.nextResult = const Result.err(
      AppError(AppErrorCode.unexpected, 'Serveur indisponible'),
    );
    final errRes = await extract(
      const OcrImageInput(
        bytes: [10, 20, 30],
        fileName: 'affiche.png',
        contentType: 'image/png',
      ),
    );
    expect(_errorCode(errRes), AppErrorCode.unexpected);
  });
}
