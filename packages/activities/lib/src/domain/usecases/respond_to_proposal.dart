import 'package:vca_shared/vca_shared.dart';

import '../entities/registration_record.dart';
import '../repositories/activity_management_repository.dart';

typedef RespondToProposal = Future<Result<RegistrationRecord>> Function({
  required RegistrationRecord registration,
  required bool accepted,
});

RespondToProposal makeRespondToProposal({
  required ActivityManagementRepository repository,
}) {
  return ({
    required RegistrationRecord registration,
    required bool accepted,
  }) async {
    return repository.respondToProposal(
      registration: registration,
      accepted: accepted,
    );
  };
}
