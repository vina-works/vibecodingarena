import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'photo_picker_types.dart';

export 'photo_picker_types.dart';

/// Ouvre le sélecteur de fichiers du navigateur pour choisir une image locale.
Future<PickedPhoto?> pickPhotoFromDevice() {
  final completer = Completer<PickedPhoto?>();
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
          PickedPhoto(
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
