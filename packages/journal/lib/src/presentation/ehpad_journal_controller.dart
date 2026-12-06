import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/ehpad_resident.dart';
import '../domain/entities/journal_entry.dart';

/// Contrôleur du journal côté EHPAD partenaire.
class EhpadJournalController extends ChangeNotifier {
  EhpadJournalController(this._useCases);

  final JournalUseCases _useCases;

  List<EhpadResident> residents = const [];
  String? selectedResidentId;
  List<JournalEntry> entries = const [];

  bool loadingResidents = false;
  bool loadingEntries = false;
  bool busy = false;
  String? error;
  String? info;

  Future<void> loadResidents(String ehpadId) async {
    loadingResidents = true;
    error = null;
    notifyListeners();

    final res = await _useCases.listEhpadResidents(ehpadId: ehpadId);
    await res.when(
      ok: (items) async {
        residents = items;
        if (items.isEmpty) {
          selectedResidentId = null;
          entries = const [];
        } else {
          final stillPresent =
              items.any((r) => r.id == selectedResidentId);
          selectedResidentId =
              stillPresent ? selectedResidentId : items.first.id;
          await _fetchEntries(selectedResidentId!);
        }
      },
      err: (e) async {
        error = e.message;
      },
    );

    loadingResidents = false;
    notifyListeners();
  }

  Future<void> selectResident(String residentId) async {
    selectedResidentId = residentId;
    error = null;
    info = null;
    await _fetchEntries(residentId);
  }

  Future<void> _fetchEntries(String residentId) async {
    loadingEntries = true;
    notifyListeners();

    final res = await _useCases.listEntries(careRecipientId: residentId);
    res.when(
      ok: (items) => entries = items,
      err: (e) => error = e.message,
    );

    loadingEntries = false;
    notifyListeners();
  }

  Future<bool> publishEntry({
    required String ehpadId,
    required String content,
    String? title,
    String? mood,
    String? meal,
  }) async {
    final residentId = selectedResidentId;
    if (residentId == null) {
      error = "Choisis d'abord un résident.";
      notifyListeners();
      return false;
    }

    busy = true;
    error = null;
    info = null;
    notifyListeners();

    final res = await _useCases.createEntry(
      ehpadId: ehpadId,
      careRecipientId: residentId,
      title: title,
      content: content,
      mood: mood,
      meal: meal,
    );

    final ok = res.when(
      ok: (entry) {
        entries = [entry, ...entries];
        info = 'Nouvelle publiée dans le journal du résident.';
        return true;
      },
      err: (e) {
        error = e.message;
        return false;
      },
    );

    busy = false;
    notifyListeners();
    return ok;
  }
}
