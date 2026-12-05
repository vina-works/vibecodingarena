import 'package:vca_shared/vca_shared.dart';

/// Contrat de la transcription. L'audio ne quitte jamais le téléphone :
/// l'implémentation transcrit sur l'appareil.
abstract interface class Transcriber {
  /// Transcrit en français l'enregistrement rangé à [audioPath].
  Future<Result<String>> transcribe({required String audioPath});
}
