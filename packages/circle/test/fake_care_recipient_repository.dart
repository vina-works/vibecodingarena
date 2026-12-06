import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/repositories/care_recipient_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakeCareRecipientRepository implements CareRecipientRepository {
  FakeCareRecipientRepository({
    List<CareRecipient> careRecipients = const [],
    this.listError,
    this.createError,
    this.updateCityError,
    this.updateInterestsError,
  }) : careRecipients = [...careRecipients];

  final List<CareRecipient> careRecipients;
  AppError? listError;
  AppError? createError;
  int createCalls = 0;
  int listCalls = 0;
  String? lastFullName;
  String? lastCity;
  List<String>? lastInterests;

  AppError? updateCityError;
  int updateCityCalls = 0;
  String? lastUpdateCareRecipientId;

  AppError? updateInterestsError;
  int updateInterestsCalls = 0;

  /// Les membres de chaque cercle, par identifiant de personne aidée.
  final Map<String, List<CircleMember>> circleMembers = {};
  AppError? membersError;
  String? lastMembersCareRecipientId;
  int listMembersCalls = 0;

  /// La fiche liée au compte connecté, comme le compte Aîné la voit.
  CareRecipient? linked;
  AppError? linkedError;

  @override
  Future<Result<CareRecipient?>> linkedCareRecipient() async {
    final error = linkedError;
    return error == null ? Result.ok(linked) : Result.err(error);
  }

  @override
  Future<Result<List<CareRecipient>>> listMyCareRecipients() async {
    listCalls++;
    final error = listError;
    return error == null ? Result.ok([...careRecipients]) : Result.err(error);
  }

  @override
  Future<Result<CareRecipient>> createCareRecipient(
      {required String fullName, String? city, List<String> interests = const []}) async {
    createCalls++;
    lastFullName = fullName;
    lastCity = city;
    lastInterests = interests;
    final error = createError;
    if (error != null) return Result.err(error);
    final created =
        CareRecipient(id: 'proche-${careRecipients.length + 1}', fullName: fullName, city: city, interests: interests);
    careRecipients.add(created);
    return Result.ok(created);
  }

  @override
  Future<Result<CareRecipient>> updateCareRecipientCity({required String careRecipientId, required String? city}) async {
    updateCityCalls++;
    lastUpdateCareRecipientId = careRecipientId;
    lastCity = city;
    final error = updateCityError;
    if (error != null) return Result.err(error);
    final index = careRecipients.indexWhere((c) => c.id == careRecipientId);
    if (index < 0) return const Result.err(AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça."));
    final current = careRecipients[index];
    final updated = CareRecipient(id: careRecipientId, fullName: current.fullName, city: city, interests: current.interests, hasElderAccount: current.hasElderAccount);
    careRecipients[index] = updated;
    return Result.ok(updated);
  }

  @override
  Future<Result<CareRecipient>> updateCareRecipientInterests(
      {required String careRecipientId, required List<String> interests}) async {
    updateInterestsCalls++;
    lastUpdateCareRecipientId = careRecipientId;
    lastInterests = interests;
    final error = updateInterestsError;
    if (error != null) return Result.err(error);
    final index = careRecipients.indexWhere((c) => c.id == careRecipientId);
    if (index < 0) return const Result.err(AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça."));
    final current = careRecipients[index];
    final updated = CareRecipient(id: careRecipientId, fullName: current.fullName, city: current.city, interests: interests, hasElderAccount: current.hasElderAccount);
    careRecipients[index] = updated;
    return Result.ok(updated);
  }

  @override
  Future<Result<List<CircleMember>>> listCircleMembers({required String careRecipientId}) async {
    listMembersCalls++;
    lastMembersCareRecipientId = careRecipientId;
    final error = membersError;
    return error == null ? Result.ok([...?circleMembers[careRecipientId]]) : Result.err(error);
  }
}
