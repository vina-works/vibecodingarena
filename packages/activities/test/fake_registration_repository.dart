import 'package:vca_activities/src/domain/repositories/registration_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository en mémoire : il tient la règle de la base, une seule
/// inscription par activité et par personne aidée. [failure], s'il est donné,
/// est rendu à chaque appel. [registrations] liste les couples « activité/proche ».
class FakeRegistrationRepository implements RegistrationRepository {
  FakeRegistrationRepository({Iterable<String> registrations = const [], this.failure})
      : registrations = {...registrations};

  final Set<String> registrations;
  final AppError? failure;
  int proposeCalls = 0;

  @override
  Future<Result<void>> proposeActivity({
    required String activityId,
    required String careRecipientId,
  }) async {
    proposeCalls++;
    if (failure != null) return Result.err(failure!);
    if (!registrations.add('$activityId/$careRecipientId')) {
      return const Result.err(alreadyProposedError);
    }
    return const Result.ok(null);
  }
}
