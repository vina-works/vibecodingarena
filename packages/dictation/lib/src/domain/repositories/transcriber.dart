import 'dart:async';
import 'dart:typed_data';

import 'package:vca_shared/vca_shared.dart';

/// Jeton d'annulation d'une session de dictée en cours.
///
/// Permet à la présentation ou aux cas d'utilisation d'interrompre
/// la transcription sans attendre le retour du serveur et d'abandonner
/// l'extraction quand l'aidant quitte l'écran.
class DictationCancellation {
  final Completer<void> _completer = Completer<void>();

  /// Indique si l'annulation a été demandée.
  bool get isCancelled => _completer.isCompleted;

  /// Complété dès que [cancel] est appelé.
  Future<void> get whenCancelled => _completer.future;

  /// Déclenche l'annulation de la dictée. Appel idempotent.
  void cancel() {
    if (!_completer.isCompleted) {
      _completer.complete();
    }
  }
}

/// Contrat de la transcription en streaming. L'audio part vers le serveur,
/// [onPartial] reçoit le texte cumulé à chaque évolution, la valeur rendue
/// est le texte final.
abstract interface class Transcriber {
  /// Transcrit en streaming le flux audio [audio].
  ///
  /// [onPartial] reçoit le texte cumulé à chaque évolution.
  /// [cancellation] permet d'interrompre la transcription en cours.
  /// La valeur rendue est le texte final.
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  });
}
