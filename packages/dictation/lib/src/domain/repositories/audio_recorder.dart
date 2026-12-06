import 'dart:typed_data';

import 'package:vca_shared/vca_shared.dart';

/// Contrat de l'enregistreur : le micro du téléphone, le temps d'une dictée.
abstract interface class AudioRecorder {
  /// Ouvre le micro. Une erreur dit en une phrase pourquoi il reste fermé.
  Future<Result<void>> start();

  /// Flux des trames audio capturées par le micro.
  Stream<Uint8List> get audio;

  /// Ferme le micro et termine le flux audio.
  Future<void> stop();
}
