import 'package:image_picker/image_picker.dart';
import 'package:vca_ocr/vca_ocr.dart';

enum DocumentImageSource { camera, gallery }

/// Rend la photo choisie, ou `null` si la personne n'en a pas choisi.
typedef PickDocumentImage =
    Future<OcrImageInput?> Function(DocumentImageSource source);

/// Prend une photo ou choisit une image, puis la prépare pour la lecture.
/// [pickFile] remplace le sélecteur du téléphone dans les tests.
Future<OcrImageInput?> pickDocumentImage(
  DocumentImageSource source, {
  Future<XFile?> Function(ImageSource source)? pickFile,
}) async {
  final file = await (pickFile ?? _pickWithImagePicker)(
    source == DocumentImageSource.camera
        ? ImageSource.camera
        : ImageSource.gallery,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  return OcrImageInput(
    bytes: bytes,
    fileName: file.name,
    contentType: file.mimeType ?? _contentTypeOf(file.name),
  );
}

Future<XFile?> _pickWithImagePicker(ImageSource source) =>
    ImagePicker().pickImage(source: source, maxWidth: 2400, imageQuality: 88);

String _contentTypeOf(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
  return 'image/jpeg';
}
