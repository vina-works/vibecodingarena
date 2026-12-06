import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:vca_aine/document_picker.dart';

/// XFile.fromData ignore le nom hors du web : ce faux le garde.
class _Picked extends XFile {
  _Picked(this._bytes, this._name) : super('');

  final Uint8List _bytes;
  final String _name;

  @override
  String get name => _name;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;
}

void main() {
  test('la photo prise devient une image prête pour la lecture', () async {
    ImageSource? asked;
    final input = await pickDocumentImage(
      DocumentImageSource.camera,
      pickFile: (source) async {
        asked = source;
        return _Picked(Uint8List.fromList([1, 2, 3]), 'courrier.PNG');
      },
    );
    expect(asked, ImageSource.camera);
    expect(input?.bytes, [1, 2, 3]);
    expect(input?.fileName, 'courrier.PNG');
    expect(input?.contentType, 'image/png');
  });

  test('la galerie est demandée pour une photo déjà prise', () async {
    ImageSource? asked;
    final input = await pickDocumentImage(
      DocumentImageSource.gallery,
      pickFile: (source) async {
        asked = source;
        return _Picked(Uint8List.fromList([9]), 'flyer.jpg');
      },
    );
    expect(asked, ImageSource.gallery);
    expect(input?.contentType, 'image/jpeg');
  });

  test('sans photo choisie ou avec une image vide, rien n\'est lu', () async {
    expect(
      await pickDocumentImage(
        DocumentImageSource.camera,
        pickFile: (_) async => null,
      ),
      isNull,
    );
    expect(
      await pickDocumentImage(
        DocumentImageSource.camera,
        pickFile: (_) async => _Picked(Uint8List(0), 'vide.jpg'),
      ),
      isNull,
    );
  });
}
