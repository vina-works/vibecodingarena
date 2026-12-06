import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/ocr_document.dart';

/// État de lecture optique (OCR) pour l'interface partenaire.
class OcrController extends ChangeNotifier {
  OcrController(this._useCases);

  final OcrUseCases _useCases;

  bool busy = false;
  String? error;
  OcrResult? lastResult;

  Future<OcrResult?> extractFromImage(OcrImageInput input) async {
    busy = true;
    error = null;
    notifyListeners();

    final res = await _useCases.extractText(input);
    final extracted = res.when(
      ok: (result) {
        lastResult = result;
        return result;
      },
      err: (err) {
        error = err.message;
        return null;
      },
    );

    busy = false;
    notifyListeners();
    return extracted;
  }

  void clear() {
    error = null;
    lastResult = null;
    notifyListeners();
  }
}
