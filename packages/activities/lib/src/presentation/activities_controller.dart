import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/care_recipient_summary.dart';
import '../domain/entities/csv_activity_row.dart';
import '../domain/entities/managed_activity.dart';
import '../domain/entities/registration_record.dart';

const List<String> activityThemes = [
  'Chant',
  'Sport doux',
  'Jeux',
  'Sortie',
  'Atelier créatif',
  'Numérique',
];

class ActivitiesController extends ChangeNotifier {
  ActivitiesController(this._useCases);

  final ActivitiesUseCases _useCases;

  List<ManagedActivity> catalog = const [];
  List<ManagedActivity> organizationActivities = const [];
  List<CareRecipientSummary> careRecipients = const [];
  List<RegistrationRecord> myRegistrations = const [];

  String searchQuery = '';
  String? selectedTheme;

  bool loadingCatalog = false;
  bool loadingOrganizer = false;
  bool loadingRegistrations = false;
  bool busy = false;
  String? error;
  String? info;

  Future<void> loadCatalog({String? search, String? theme}) async {
    if (search != null) searchQuery = search;
    if (theme != null) {
      selectedTheme = theme.isEmpty ? null : theme;
    }
    loadingCatalog = true;
    error = null;
    notifyListeners();

    final res = await _useCases.listCatalog(
      search: searchQuery,
      theme: selectedTheme,
    );
    res.when(
      ok: (items) => catalog = items,
      err: (e) => error = e.message,
    );

    loadingCatalog = false;
    notifyListeners();
  }

  Future<void> clearThemeFilter() => loadCatalog(theme: '');

  Future<void> loadOrganizationActivities(String organizationId) async {
    loadingOrganizer = true;
    error = null;
    notifyListeners();

    final res = await _useCases.listByOrganization(organizationId);
    res.when(
      ok: (items) => organizationActivities = items,
      err: (e) => error = e.message,
    );

    loadingOrganizer = false;
    notifyListeners();
  }

  Future<void> loadFamilyData() async {
    loadingRegistrations = true;
    error = null;
    notifyListeners();

    final crRes = await _useCases.listMyCareRecipients();
    crRes.when(
      ok: (items) => careRecipients = items,
      err: (e) => error = e.message,
    );

    final regRes = await _useCases.listMyRegistrations();
    regRes.when(
      ok: (items) => myRegistrations = items,
      err: (e) => error ??= e.message,
    );

    loadingRegistrations = false;
    notifyListeners();
  }

  Future<bool> createActivity({
    required String organizationId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    required int capacity,
    required String theme,
    bool stepFree = false,
    bool companionWelcome = true,
  }) async {
    return _runBusy(() async {
      final res = await _useCases.createActivity(
        organizationId: organizationId,
        title: title,
        description: description,
        startsAt: startsAt,
        endsAt: endsAt,
        location: location,
        capacity: capacity,
        theme: theme,
        stepFree: stepFree,
        companionWelcome: companionWelcome,
      );
      return res.when(
        ok: (created) {
          organizationActivities = [...organizationActivities, created]
            ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
          catalog = [...catalog, created]
            ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
          info = 'Activité publiée.';
          return true;
        },
        err: (e) {
          error = e.message;
          return false;
        },
      );
    });
  }

  Future<bool> updateActivity({
    required String activityId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    required int capacity,
    required String theme,
    required bool stepFree,
    required bool companionWelcome,
  }) async {
    return _runBusy(() async {
      final res = await _useCases.updateActivity(
        activityId: activityId,
        title: title,
        description: description,
        startsAt: startsAt,
        endsAt: endsAt,
        location: location,
        capacity: capacity,
        theme: theme,
        stepFree: stepFree,
        companionWelcome: companionWelcome,
      );
      return res.when(
        ok: (updated) {
          organizationActivities = organizationActivities
              .map((a) => a.id == updated.id ? updated : a)
              .toList()
            ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
          catalog = catalog
              .map((a) => a.id == updated.id ? updated : a)
              .toList()
            ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
          info = 'Activité mise à jour.';
          return true;
        },
        err: (e) {
          error = e.message;
          return false;
        },
      );
    });
  }

  Future<bool> cancelActivity(String activityId) async {
    return _runBusy(() async {
      final res = await _useCases.cancelActivity(activityId);
      return res.when(
        ok: (cancelled) {
          organizationActivities = organizationActivities
              .map((a) => a.id == cancelled.id ? cancelled : a)
              .toList();
          catalog = catalog
              .map((a) => a.id == cancelled.id ? cancelled : a)
              .toList();
          info = 'Activité annulée.';
          return true;
        },
        err: (e) {
          error = e.message;
          return false;
        },
      );
    });
  }

  Future<bool> deleteActivity(String activityId) async {
    return _runBusy(() async {
      final res = await _useCases.deleteActivity(activityId);
      return res.when(
        ok: (_) {
          organizationActivities = organizationActivities
              .where((a) => a.id != activityId)
              .toList();
          catalog = catalog.where((a) => a.id != activityId).toList();
          info = 'Activité supprimée.';
          return true;
        },
        err: (e) {
          error = e.message;
          return false;
        },
      );
    });
  }

  Future<ManagedActivity?> addActivityPhoto({
    required String activityId,
    required String photoUrl,
  }) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();

    ManagedActivity? updated;
    final res = await _useCases.addActivityPhoto(
      activityId: activityId,
      photoUrl: photoUrl,
    );
    res.when(
      ok: (act) {
        updated = act;
        organizationActivities = organizationActivities
            .map((a) => a.id == act.id ? act : a)
            .toList();
        catalog = catalog.map((a) => a.id == act.id ? act : a).toList();
        info = 'Photo ajoutée pour les participants.';
      },
      err: (e) => error = e.message,
    );

    busy = false;
    notifyListeners();
    return updated;
  }

  Future<ManagedActivity?> uploadActivityPhoto({
    required String activityId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();

    ManagedActivity? updated;
    final res = await _useCases.uploadActivityPhoto(
      activityId: activityId,
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
    );
    res.when(
      ok: (act) {
        updated = act;
        organizationActivities = organizationActivities
            .map((a) => a.id == act.id ? act : a)
            .toList();
        catalog = catalog.map((a) => a.id == act.id ? act : a).toList();
        info = 'Photo téléversée pour les participants.';
      },
      err: (e) => error = e.message,
    );

    busy = false;
    notifyListeners();
    return updated;
  }

  Future<List<RegistrationRecord>> loadActivityRegistrations(
    String activityId,
  ) async {
    final res = await _useCases.listRegistrationsForActivity(activityId);
    return res.when(
      ok: (items) => items,
      err: (e) {
        error = e.message;
        notifyListeners();
        return const [];
      },
    );
  }

  Future<CareRecipientSummary?> createQuickCareRecipient(
    String fullName,
  ) async {
    busy = true;
    error = null;
    notifyListeners();

    CareRecipientSummary? created;
    final res = await _useCases.createQuickCareRecipient(fullName: fullName);
    res.when(
      ok: (cr) {
        created = cr;
        careRecipients = [...careRecipients, cr]
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
      },
      err: (e) => error = e.message,
    );

    busy = false;
    notifyListeners();
    return created;
  }

  Future<bool> proposeActivity({
    required String activityId,
    required String careRecipientId,
  }) async {
    return _runBusy(() async {
      final res = await _useCases.proposeActivity(
        activityId: activityId,
        careRecipientId: careRecipientId,
      );
      return res.when(
        ok: (reg) {
          myRegistrations = [reg, ...myRegistrations];
          info = "Proposition envoyée. L'aîné garde le choix d'accepter.";
          return true;
        },
        err: (e) {
          error = e.message;
          return false;
        },
      );
    });
  }

  Future<bool> respondToProposal({
    required RegistrationRecord registration,
    required bool accepted,
  }) async {
    return _runBusy(() async {
      final res = await _useCases.respondToProposal(
        registration: registration,
        accepted: accepted,
      );
      return res.when(
        ok: (updated) {
          myRegistrations = myRegistrations
              .map((r) => r.id == updated.id ? updated : r)
              .toList();
          info = accepted
              ? 'Activité acceptée. La tâche accompagner a été ajoutée au planning.'
              : 'Proposition marquée comme refusée.';
          return true;
        },
        err: (e) {
          error = e.message;
          return false;
        },
      );
    });
  }

  Future<RegistrationRecord?> markAttendance({
    required String registrationId,
    required AttendanceStatus attendance,
    String? note,
  }) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();

    RegistrationRecord? updated;
    final res = await _useCases.markAttendance(
      registrationId: registrationId,
      attendance: attendance,
      note: note,
    );
    res.when(
      ok: (reg) {
        updated = reg;
        myRegistrations = myRegistrations
            .map((r) => r.id == reg.id ? reg : r)
            .toList();
        info = '${reg.careRecipientName} : ${attendance.label}.';
      },
      err: (e) => error = e.message,
    );

    busy = false;
    notifyListeners();
    return updated;
  }

  CsvParseResult previewCsvImport(String rawCsv) => _useCases.parseCsv(rawCsv);

  Future<int> importCsvActivities({
    required String organizationId,
    required List<CsvActivityRow> rows,
  }) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();

    var importedCount = 0;
    final createdList = <ManagedActivity>[];
    for (final row in rows) {
      final res = await _useCases.createActivity(
        organizationId: organizationId,
        title: row.title,
        description: row.description,
        startsAt: row.startsAt,
        endsAt: row.endsAt,
        location: row.location,
        capacity: row.capacity,
        theme: row.theme,
        stepFree: row.stepFree,
        companionWelcome: row.companionWelcome,
      );
      res.when(
        ok: (created) {
          importedCount++;
          createdList.add(created);
        },
        err: (e) => error ??= e.message,
      );
    }

    if (createdList.isNotEmpty) {
      organizationActivities = [...organizationActivities, ...createdList]
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      catalog = [...catalog, ...createdList]
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      info = '$importedCount activité(s) importée(s).';
    }

    busy = false;
    notifyListeners();
    return importedCount;
  }

  Future<bool> _runBusy(Future<bool> Function() action) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();
    final result = await action();
    busy = false;
    notifyListeners();
    return result;
  }
}
