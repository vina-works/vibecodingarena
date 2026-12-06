import 'dart:typed_data';

import 'package:vca_shared/vca_shared.dart';

/// Contrat de la transcription en streaming. L'audio part vers le serveur,
/// [onPartial] reçoit le texte cumulé à chaque évolution, la valeur rendue
/// est le texte final.
abstract interface class Transcriber {
  /// Transcrit en streaming le flux audio [audio].
  ///
  /// [onPartial] reçoit le texte cumulé à chaque évolution.
  /// La valeur rendue est le texte final.
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
  });
}
