import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/care_recipient_summary.dart';
import 'package:vca_activities/src/domain/entities/managed_activity.dart';
import 'package:vca_activities/src/domain/entities/registration_record.dart';
import 'package:vca_activities/src/domain/repositories/activity_management_repository.dart';
import 'package:vca_activities/src/domain/usecases/add_activity_photo.dart';
import 'package:vca_activities/src/domain/usecases/cancel_activity.dart';
import 'package:vca_activities/src/domain/usecases/create_activity.dart';
import 'package:vca_activities/src/domain/usecases/create_quick_care_recipient.dart';
import 'package:vca_activities/src/domain/usecases/list_catalog_activities.dart';
import 'package:vca_activities/src/domain/usecases/mark_attendance.dart';
import 'package:vca_activities/src/domain/usecases/propose_managed_activity.dart';
import 'package:vca_activities/src/domain/usecases/respond_to_proposal.dart';
import 'package:vca_activities/src/domain/usecases/update_activity.dart';
import 'package:vca_activities/src/domain/usecases/upload_activity_photo.dart';
import 'package:vca_shared/vca_shared.dart';

class FakeActivityRepository implements ActivityManagementRepository {
  int createCalls = 0;
  int photoCalls = 0;
  int proposeCalls = 0;
  int respondCalls = 0;
  String? lastSearch;
  String? lastTheme;

  final List<ManagedActivity> activities = [];
  final List<RegistrationRecord> registrations = [];
  final List<CareRecipientSummary> careRecipients = [];

  @override
  Future<Result<ManagedActivity>> addActivityPhoto({
    required String activityId,
    required String photoUrl,
  }) async {
    photoCalls++;
    final idx = activities.indexWhere((a) => a.id == activityId);
    final act = activities[idx];
    final updated = ManagedActivity(
      id: act.id,
      organizationId: act.organizationId,
      organizationName: act.organizationName,
      organizationType: act.organizationType,
      title: act.title,
      description: act.description,
      startsAt: act.startsAt,
      endsAt: act.endsAt,
      location: act.location,
      capacity: act.capacity,
      registeredCount: act.registeredCount,
      theme: act.theme,
      photos: [...act.photos, photoUrl],
      stepFree: act.stepFree,
      companionWelcome: act.companionWelcome,
      cancelledAt: act.cancelledAt,
      priceType: act.priceType,
      priceEur: act.priceEur,
      registrationUrl: act.registrationUrl,
      sourceUrl: act.sourceUrl,
      createdAt: act.createdAt,
    );
    activities[idx] = updated;
    return Result.ok(updated);
  }

  @override
  Future<Result<ManagedActivity>> uploadActivityPhoto({
    required String activityId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) {
    return addActivityPhoto(
      activityId: activityId,
      photoUrl: 'https://storage.local/activity-photos/$activityId/$fileName',
    );
  }

  @override
  Future<Result<ManagedActivity>> createActivity({
    required String organizationId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    int? capacity,
    required String theme,
    bool stepFree = false,
    bool companionWelcome = true,
  }) async {
    createCalls++;
    final act = ManagedActivity(
      id: 'act-${activities.length + 1}',
      organizationId: organizationId,
      organizationName: 'Club des Lilas',
      organizationType: 'association',
      title: title,
      description: description,
      startsAt: startsAt,
      endsAt: endsAt,
      location: location,
      capacity: capacity,
      registeredCount: 0,
      theme: theme,
      photos: const [],
      stepFree: stepFree,
      companionWelcome: companionWelcome,
      createdAt: DateTime.utc(2026, 12, 5),
    );
    activities.add(act);
    return Result.ok(act);
  }

  @override
  Future<Result<ManagedActivity>> updateActivity({
    required String activityId,
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    required String location,
    int? capacity,
    required String theme,
    required bool stepFree,
    required bool companionWelcome,
  }) async {
    final idx = activities.indexWhere((a) => a.id == activityId);
    final old = activities[idx];
    final updated = ManagedActivity(
      id: old.id,
      organizationId: old.organizationId,
      organizationName: old.organizationName,
      organizationType: old.organizationType,
      title: title,
      description: description,
      startsAt: startsAt,
      endsAt: endsAt,
      location: location,
      capacity: capacity,
      registeredCount: old.registeredCount,
      theme: theme,
      photos: old.photos,
      stepFree: stepFree,
      companionWelcome: companionWelcome,
      cancelledAt: old.cancelledAt,
      priceType: old.priceType,
      priceEur: old.priceEur,
      registrationUrl: old.registrationUrl,
      sourceUrl: old.sourceUrl,
      createdAt: old.createdAt,
    );
    activities[idx] = updated;
    return Result.ok(updated);
  }

  @override
  Future<Result<ManagedActivity>> cancelActivity(String activityId) async {
    final idx = activities.indexWhere((a) => a.id == activityId);
    final old = activities[idx];
    final updated = ManagedActivity(
      id: old.id,
      organizationId: old.organizationId,
      organizationName: old.organizationName,
      organizationType: old.organizationType,
      title: old.title,
      description: old.description,
      startsAt: old.startsAt,
      endsAt: old.endsAt,
      location: old.location,
      capacity: old.capacity,
      registeredCount: old.registeredCount,
      theme: old.theme,
      photos: old.photos,
      stepFree: old.stepFree,
      companionWelcome: old.companionWelcome,
      cancelledAt: DateTime.utc(2026, 12, 6),
      priceType: old.priceType,
      priceEur: old.priceEur,
      registrationUrl: old.registrationUrl,
      sourceUrl: old.sourceUrl,
      createdAt: old.createdAt,
    );
    activities[idx] = updated;
    return Result.ok(updated);
  }

  @override
  Future<Result<CareRecipientSummary>> createQuickCareRecipient({
    required String fullName,
  }) async {
    final cr = CareRecipientSummary(
      id: 'cr-${careRecipients.length + 1}',
      fullName: fullName,
    );
    careRecipients.add(cr);
    return Result.ok(cr);
  }

  @override
  Future<Result<void>> deleteActivity(String activityId) async {
    activities.removeWhere((a) => a.id == activityId);
    return const Result.ok(null);
  }

  @override
  Future<Result<List<ManagedActivity>>> listByOrganization(
    String organizationId,
  ) async {
    return Result.ok(
      activities.where((a) => a.organizationId == organizationId).toList(),
    );
  }

  @override
  Future<Result<List<ManagedActivity>>> listCatalog({
    String? search,
    String? theme,
  }) async {
    lastSearch = search;
    lastTheme = theme;
    return Result.ok(List.of(activities));
  }

  @override
  Future<Result<List<CareRecipientSummary>>> listMyCareRecipients() async =>
      Result.ok(List.of(careRecipients));

  @override
  Future<Result<List<RegistrationRecord>>> listMyRegistrations() async =>
      Result.ok(List.of(registrations));

  @override
  Future<Result<List<RegistrationRecord>>> listRegistrationsForActivity(
    String activityId,
  ) async {
    return Result.ok(
      registrations.where((r) => r.activityId == activityId).toList(),
    );
  }

  @override
  Future<Result<RegistrationRecord>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  }) async {
    proposeCalls++;
    final matched = activities.where((a) => a.id == activityId).toList();
    final act = matched.isNotEmpty ? matched.first : null;
    final crMatched =
        careRecipients.where((c) => c.id == careRecipientId).toList();
    final cr = crMatched.isNotEmpty ? crMatched.first : null;
    final reg = RegistrationRecord(
      id: 'reg-${registrations.length + 1}',
      activityId: activityId,
      activityTitle: act?.title ?? 'Atelier chant',
      activityStartsAt: act?.startsAt ?? DateTime.utc(2026, 12, 10, 14),
      activityEndsAt: act?.endsAt ?? DateTime.utc(2026, 12, 10, 16),
      activityLocation: act?.location ?? 'Salle polyvalente',
      activityPhotos: act?.photos ?? const [],
      careRecipientId: careRecipientId,
      careRecipientName: cr?.fullName ?? 'Simone',
      registeredBy: 'user-1',
      status: RegistrationStatus.proposee,
      createdAt: DateTime.utc(2026, 12, 5),
    );
    registrations.add(reg);
    return Result.ok(reg);
  }

  @override
  Future<Result<RegistrationRecord>> respondToProposal({
    required RegistrationRecord registration,
    required bool accepted,
  }) async {
    respondCalls++;
    final updated = RegistrationRecord(
      id: registration.id,
      activityId: registration.activityId,
      activityTitle: registration.activityTitle,
      activityStartsAt: registration.activityStartsAt,
      activityEndsAt: registration.activityEndsAt,
      activityLocation: registration.activityLocation,
      activityPhotos: registration.activityPhotos,
      careRecipientId: registration.careRecipientId,
      careRecipientName: registration.careRecipientName,
      registeredBy: registration.registeredBy,
      taskId: accepted ? 'task-1' : registration.taskId,
      status: accepted
          ? RegistrationStatus.acceptee
          : RegistrationStatus.refusee,
      createdAt: registration.createdAt,
    );
    final idx = registrations.indexWhere((r) => r.id == registration.id);
    if (idx >= 0) registrations[idx] = updated;
    return Result.ok(updated);
  }

  @override
  Future<Result<RegistrationRecord>> markAttendance({
    required String registrationId,
    required AttendanceStatus attendance,
    String? note,
  }) async {
    final idx = registrations.indexWhere((r) => r.id == registrationId);
    final updated = registrations[idx].copyWith(
      attendance: attendance,
      attendanceNote: note,
      clearAttendanceNote: note == null,
    );
    registrations[idx] = updated;
    return Result.ok(updated);
  }
}

AppErrorCode? _code<T>(Result<T> r) =>
    r.when(ok: (_) => null, err: (e) => e.code);

void main() {
  final start = DateTime.utc(2026, 12, 10, 14);
  final end = DateTime.utc(2026, 12, 10, 16);

  group('createActivity', () {
    test('refuse un titre trop court sans appeler le repository', () async {
      final repo = FakeActivityRepository();
      final res = await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: 'A',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Lille',
        capacity: 10,
        theme: 'Chant',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.createCalls, 0);
    });

    test('refuse une heure de fin antérieure au début', () async {
      final repo = FakeActivityRepository();
      final res = await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: 'Atelier chant',
        description: '',
        startsAt: end,
        endsAt: start,
        location: 'Lille',
        capacity: 10,
        theme: 'Chant',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.createCalls, 0);
    });

    test('refuse une capacité hors bornes', () async {
      final repo = FakeActivityRepository();
      final res = await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: 'Atelier chant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Lille',
        capacity: 0,
        theme: 'Chant',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.createCalls, 0);
    });

    test('crée une activité quand tout est valide', () async {
      final repo = FakeActivityRepository();
      final res = await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: '  Atelier chant  ',
        description: '  Chorale  ',
        startsAt: start,
        endsAt: end,
        location: '  Salle A  ',
        capacity: 15,
        theme: '  Chant  ',
      );
      expect(res.isOk, isTrue);
      expect(repo.createCalls, 1);
      expect(repo.activities.single.title, 'Atelier chant');
      expect(repo.activities.single.remainingSeats, 15);
    });

    test('accepte une capacité nulle et refuse 0 ou > 500', () async {
      final repo = FakeActivityRepository();
      final okNull = await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: 'Atelier ouvert',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Mairie',
        capacity: null,
        theme: 'Chant',
      );
      expect(okNull.isOk, isTrue);
      expect(repo.activities.single.capacity, isNull);

      final tooMany = await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: 'Atelier géant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Mairie',
        capacity: 501,
        theme: 'Chant',
      );
      expect(_code(tooMany), AppErrorCode.validation);
    });
  });

  group('addActivityPhoto', () {
    test('refuse une URL invalide', () async {
      final repo = FakeActivityRepository();
      final res = await makeAddActivityPhoto(repository: repo)(
        activityId: 'act-1',
        photoUrl: 'ftp://example.test/photo.jpg',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.photoCalls, 0);
    });

    test('ajoute une URL https valide', () async {
      final repo = FakeActivityRepository();
      await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: 'Atelier chant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Salle A',
        capacity: 10,
        theme: 'Chant',
      );
      final res = await makeAddActivityPhoto(repository: repo)(
        activityId: 'act-1',
        photoUrl: '  https://example.test/photo.jpg  ',
      );
      expect(res.isOk, isTrue);
      expect(repo.activities.single.photos, ['https://example.test/photo.jpg']);
    });
  });

  group('uploadActivityPhoto', () {
    test('refuse un fichier vide ou non image', () async {
      final repo = FakeActivityRepository();
      final emptyRes = await makeUploadActivityPhoto(repository: repo)(
        activityId: 'act-1',
        bytes: const [],
        fileName: 'photo.jpg',
        contentType: 'image/jpeg',
      );
      expect(_code(emptyRes), AppErrorCode.validation);

      final badMime = await makeUploadActivityPhoto(repository: repo)(
        activityId: 'act-1',
        bytes: const [1, 2, 3],
        fileName: 'doc.pdf',
        contentType: 'application/pdf',
      );
      expect(_code(badMime), AppErrorCode.validation);
      expect(repo.photoCalls, 0);
    });

    test('téléverse une image valide et met à jour les photos', () async {
      final repo = FakeActivityRepository();
      await makeCreateActivity(repository: repo)(
        organizationId: 'org-1',
        title: 'Atelier chant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Salle A',
        capacity: 10,
        theme: 'Chant',
      );
      final res = await makeUploadActivityPhoto(repository: repo)(
        activityId: 'act-1',
        bytes: const [137, 80, 78, 71],
        fileName: 'barbieux.png',
        contentType: 'image/png',
      );
      expect(res.isOk, isTrue);
      expect(
        repo.activities.single.photos,
        ['https://storage.local/activity-photos/act-1/barbieux.png'],
      );
    });
  });

  group('propose et réponse de l\'aîné', () {
    test('refuse un proche sans nom', () async {
      final repo = FakeActivityRepository();
      final res = await makeCreateQuickCareRecipient(repository: repo)(
        fullName: '   ',
      );
      expect(_code(res), AppErrorCode.validation);
    });

    test('refuse une proposition sans identifiant', () async {
      final repo = FakeActivityRepository();
      final res = await makeProposeManagedActivity(repository: repo)(
        activityId: '',
        careRecipientId: 'cr-1',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.proposeCalls, 0);
    });

    test('passe de proposee à acceptee et lie taskId', () async {
      final repo = FakeActivityRepository();
      final proposed = await makeProposeManagedActivity(repository: repo)(
        activityId: 'act-1',
        careRecipientId: 'cr-1',
      );
      final reg = proposed.when(ok: (r) => r, err: (_) => throw StateError(''));
      expect(reg.status, RegistrationStatus.proposee);
      expect(reg.taskId, isNull);

      final accepted = await makeRespondToProposal(repository: repo)(
        registration: reg,
        accepted: true,
      );
      final accReg =
          accepted.when(ok: (r) => r, err: (_) => throw StateError(''));
      expect(accReg.status, RegistrationStatus.acceptee);
      expect(accReg.taskId, 'task-1');
    });

    test('passe de proposee à refusee sans créer de tâche', () async {
      final repo = FakeActivityRepository();
      final proposed = await makeProposeManagedActivity(repository: repo)(
        activityId: 'act-1',
        careRecipientId: 'cr-1',
      );
      final reg = proposed.when(ok: (r) => r, err: (_) => throw StateError(''));

      final declined = await makeRespondToProposal(repository: repo)(
        registration: reg,
        accepted: false,
      );
      final decReg =
          declined.when(ok: (r) => r, err: (_) => throw StateError(''));
      expect(decReg.status, RegistrationStatus.refusee);
      expect(decReg.taskId, isNull);
    });
  });

  group('listCatalogActivities', () {
    test('nettoie les filtres vides avant délégation', () async {
      final repo = FakeActivityRepository();
      await makeListCatalogActivities(repository: repo)(
        search: '   ',
        theme: ' Chant ',
      );
      expect(repo.lastSearch, isNull);
      expect(repo.lastTheme, 'Chant');
    });
  });

  group('markAttendance', () {
    test('refuse un identifiant vide ou une note de plus de 500 caractères',
        () async {
      final repo = FakeActivityRepository();
      final resEmpty = await makeMarkAttendance(repository: repo)(
        registrationId: '   ',
        attendance: AttendanceStatus.venu,
      );
      expect(_code(resEmpty), AppErrorCode.validation);

      final resLong = await makeMarkAttendance(repository: repo)(
        registrationId: 'reg-1',
        attendance: AttendanceStatus.venu,
        note: 'a' * 501,
      );
      expect(_code(resLong), AppErrorCode.validation);
    });

    test('enregistre Venu avec un message nettoyé et permet Pas venu',
        () async {
      final repo = FakeActivityRepository();
      await repo.proposeActivity(activityId: 'act-1', careRecipientId: 'cr-1');

      final res = await makeMarkAttendance(repository: repo)(
        registrationId: 'reg-1',
        attendance: AttendanceStatus.venu,
        note: '  Très bonne participation  ',
      );
      final updated = res.when(ok: (r) => r, err: (_) => throw StateError(''));
      expect(updated.attendance, AttendanceStatus.venu);
      expect(updated.attendanceNote, 'Très bonne participation');

      final resAbsent = await makeMarkAttendance(repository: repo)(
        registrationId: 'reg-1',
        attendance: AttendanceStatus.pasVenu,
        note: '   ',
      );
      final updatedAbsent =
          resAbsent.when(ok: (r) => r, err: (_) => throw StateError(''));
      expect(updatedAbsent.attendance, AttendanceStatus.pasVenu);
      expect(updatedAbsent.attendanceNote, isNull);
    });
  });

  group('updateActivity et cancelActivity', () {
    test('refuse un identifiant vide et met à jour les options accessibilité',
        () async {
      final repo = FakeActivityRepository();
      await repo.createActivity(
        organizationId: 'org-1',
        title: 'Thé dansant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Salle des fêtes',
        capacity: 40,
        theme: 'Sortie',
      );

      final invalid = await makeUpdateActivity(repository: repo)(
        activityId: ' ',
        title: 'Thé dansant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Salle des fêtes',
        capacity: 40,
        theme: 'Sortie',
        stepFree: true,
        companionWelcome: false,
      );
      expect(_code(invalid), AppErrorCode.validation);

      final updatedRes = await makeUpdateActivity(repository: repo)(
        activityId: 'act-1',
        title: 'Thé dansant adapté',
        description: 'Avec orchestre',
        startsAt: start,
        endsAt: end,
        location: 'Salle des fêtes',
        capacity: 35,
        theme: 'Sortie',
        stepFree: true,
        companionWelcome: false,
      );
      final updated =
          updatedRes.when(ok: (a) => a, err: (_) => throw StateError(''));
      expect(updated.title, 'Thé dansant adapté');
      expect(updated.stepFree, isTrue);
      expect(updated.companionWelcome, isFalse);

      final cancelledRes =
          await makeCancelActivity(repository: repo)('act-1');
      final cancelled =
          cancelledRes.when(ok: (a) => a, err: (_) => throw StateError(''));
      expect(cancelled.isCancelled, isTrue);
    });

    test('updateActivity accepte une capacité nulle et refuse 0', () async {
      final repo = FakeActivityRepository();
      await repo.createActivity(
        organizationId: 'org-1',
        title: 'Thé dansant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Salle des fêtes',
        capacity: 40,
        theme: 'Sortie',
      );

      final zeroRes = await makeUpdateActivity(repository: repo)(
        activityId: 'act-1',
        title: 'Thé dansant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Salle des fêtes',
        capacity: 0,
        theme: 'Sortie',
        stepFree: false,
        companionWelcome: true,
      );
      expect(_code(zeroRes), AppErrorCode.validation);

      final nullRes = await makeUpdateActivity(repository: repo)(
        activityId: 'act-1',
        title: 'Thé dansant',
        description: '',
        startsAt: start,
        endsAt: end,
        location: 'Salle des fêtes',
        capacity: null,
        theme: 'Sortie',
        stepFree: false,
        companionWelcome: true,
      );
      final updated =
          nullRes.when(ok: (a) => a, err: (_) => throw StateError(''));
      expect(updated.capacity, isNull);
    });
  });
}
