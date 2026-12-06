import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:vca_ocr/vca_ocr.dart';
import 'package:web/web.dart' as web;

/// Ouvre le sélecteur de fichiers du navigateur pour choisir une image locale.
Future<OcrImageInput?> pickPhotoFromDevice() {
  final completer = Completer<OcrImageInput?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*';

  input.onChange.listen((_) {
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final reader = web.FileReader();
    reader.onLoadEnd.listen((_) {
      final result = reader.result;
      if (result == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final buffer = (result as JSArrayBuffer).toDart;
      final bytes = Uint8List.view(buffer);
      if (!completer.isCompleted) {
        completer.complete(
          OcrImageInput(
            bytes: bytes,
            fileName: file.name,
            contentType: file.type.isEmpty ? 'image/jpeg' : file.type,
          ),
        );
      }
    });
    reader.readAsArrayBuffer(file);
  });

  input.click();
  return completer.future;
}
