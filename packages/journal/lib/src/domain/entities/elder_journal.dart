import 'journal_entry.dart';

/// Les nouvelles que l'EHPAD de la personne aidée a publiées sur elle.
/// L'établissement est null quand la fiche n'est rattachée à aucun EHPAD.
class ElderJournal {
  const ElderJournal({required this.organizationName, required this.entries});

  final String? organizationName;
  final List<JournalEntry> entries;
}
