import 'package:vca_shared/vca_shared.dart';

/// Contrat de l'enregistreur : le micro du téléphone, le temps d'une dictée.
/// L'audio reste sur l'appareil.
abstract interface class AudioRecorder {
  /// Ouvre le micro. Une erreur dit en une phrase pourquoi il reste fermé.
  Future<Result<void>> start();

  /// Ferme le micro et rend le chemin de l'audio, rangé sur le téléphone.
  Future<Result<String>> stop();
}
