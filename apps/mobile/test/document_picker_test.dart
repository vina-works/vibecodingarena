import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_mobile/document_picker.dart';

void main() {
  test('caméra : pickFile reçoit ImageSource.camera et conserve bytes, fileName et contentType', () async {
    ImageSource? receivedSource;
    final bytes = [1, 2, 3, 4];
    final file = XFile.fromData(
      Uint8List.fromList(bytes),
      path: 'facture.png',
      mimeType: 'image/png',
    );

    final result = await pickDocumentImage(
      DocumentImageSource.camera,
      pickFile: (source) async {
        receivedSource = source;
        return file;
      },
    );

    expect(receivedSource, ImageSource.camera);
    expect(result, isNotNull);
    expect(result!.bytes, bytes);
    expect(result.fileName, 'facture.png');
    expect(result.contentType, 'image/png');
  });

  test('galerie : pickFile reçoit ImageSource.gallery', () async {
    ImageSource? receivedSource;
    final file = XFile.fromData(Uint8List.fromList([1]), path: 'doc.jpg');

    await pickDocumentImage(
      DocumentImageSource.gallery,
      pickFile: (source) async {
        receivedSource = source;
        return file;
      },
    );

    expect(receivedSource, ImageSource.gallery);
  });

  test('fichier annulé (null) : rend null', () async {
    final result = await pickDocumentImage(
      DocumentImageSource.camera,
      pickFile: (_) async => null,
    );

    expect(result, isNull);
  });

  test('fichier vide : rend null', () async {
    final file = XFile.fromData(Uint8List(0), path: 'vide.png');

    final result = await pickDocumentImage(
      DocumentImageSource.camera,
      pickFile: (_) async => file,
    );

    expect(result, isNull);
  });

  test('sans mimeType, le type se déduit du nom (.png donne image/png, .jpg donne image/jpeg)', () async {
    final png = XFile.fromData(Uint8List.fromList([1]), path: 'scan.png');
    final resPng = await pickDocumentImage(
      DocumentImageSource.camera,
      pickFile: (_) async => png,
    );
    expect(resPng?.contentType, 'image/png');

    final jpg = XFile.fromData(Uint8List.fromList([1]), path: 'scan.jpg');
    final resJpg = await pickDocumentImage(
      DocumentImageSource.camera,
      pickFile: (_) async => jpg,
    );
    expect(resJpg?.contentType, 'image/jpeg');
  });

  test('un mimeType fourni est conservé', () async {
    final file = XFile.fromData(
      Uint8List.fromList([1]),
      path: 'scan.custom',
      mimeType: 'image/webp',
    );

    final result = await pickDocumentImage(
      DocumentImageSource.camera,
      pickFile: (_) async => file,
    );

    expect(result?.contentType, 'image/webp');
  });
}
