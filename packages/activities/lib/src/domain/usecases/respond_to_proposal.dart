import 'package:vca_shared/vca_shared.dart';

import '../entities/registration.dart';
import '../repositories/activity_repository.dart';

typedef RespondToProposal = Future<Result<Registration>> Function({
  required Registration registration,
  required bool accepted,
});

RespondToProposal makeRespondToProposal({
  required ActivityRepository repository,
}) {
  return ({
    required Registration registration,
    required bool accepted,
  }) async {
    return repository.respondToProposal(
      registration: registration,
      accepted: accepted,
    );
  };
}
