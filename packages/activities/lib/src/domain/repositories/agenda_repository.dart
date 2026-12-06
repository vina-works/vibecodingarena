import 'package:vca_shared/vca_shared.dart';

import '../entities/agenda_entry.dart';

/// Contrat de l'agenda de la personne aidée : ses inscriptions acceptées,
/// activités et visites, sans écriture.
abstract interface class AgendaRepository {
  /// Les rendez-vous acceptés et non annulés de cette fiche, du plus proche au
  /// plus lointain. `endsAfter` garde ceux qui finissent à cet instant ou
  /// après, `startsBefore` ceux qui commencent strictement avant. Sans borne,
  /// pas de filtre.
  Future<Result<List<AgendaEntry>>> acceptedEntries({
    required String careRecipientId,
    DateTime? endsAfter,
    DateTime? startsBefore,
  });
}
