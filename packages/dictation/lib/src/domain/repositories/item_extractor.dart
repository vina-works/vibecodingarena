import 'package:vca_shared/vca_shared.dart';

import '../entities/proposals.dart';

/// Contrat de l'extraction : du texte d'une dictée aux propositions.
/// Rien n'est écrit en base : seules des propositions reviennent.
abstract interface class ItemExtractor {
  /// Tire de [text] les tâches et les dépenses proposées pour la personne aidée.
  /// Le backend refuse un appelant hors du cercle de [careRecipientId].
  Future<Result<Proposals>> extract({
    required String careRecipientId,
    required String text,
  });
}
