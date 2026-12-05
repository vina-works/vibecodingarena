import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/repositories/care_recipient_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : les tests ne touchent jamais le réseau.
class FakeCareRecipientRepository implements CareRecipientRepository {
  FakeCareRecipientRepository({List<CareRecipient> careRecipients = const [], this.listError, this.createError})
      : careRecipients = [...careRecipients];

  final List<CareRecipient> careRecipients;
  AppError? listError;
  AppError? createError;
  int createCalls = 0;
  String? lastFullName;

  /// Les membres de chaque cercle, par identifiant de personne aidée.
  final Map<String, List<CircleMember>> circleMembers = {};
  AppError? membersError;
  String? lastMembersCareRecipientId;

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
    final error = listError;
    return error == null ? Result.ok([...careRecipients]) : Result.err(error);
  }

  @override
  Future<Result<CareRecipient>> createCareRecipient({required String fullName}) async {
    createCalls++;
    lastFullName = fullName;
    final error = createError;
    if (error != null) return Result.err(error);
    final created = CareRecipient(id: 'proche-${careRecipients.length + 1}', fullName: fullName);
    careRecipients.add(created);
    return Result.ok(created);
  }

  @override
  Future<Result<List<CircleMember>>> listCircleMembers({required String careRecipientId}) async {
    lastMembersCareRecipientId = careRecipientId;
    final error = membersError;
    return error == null ? Result.ok([...?circleMembers[careRecipientId]]) : Result.err(error);
  }
}
