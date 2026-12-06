import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_member.dart';
import '../repositories/care_recipient_repository.dart';

typedef SetPhoneShared = Future<Result<CircleMember>> Function({
  required String careRecipientId,
  required bool shared,
});

SetPhoneShared makeSetPhoneShared({required CareRecipientRepository repository}) =>
    ({required String careRecipientId, required bool shared}) =>
        repository.setPhoneShared(careRecipientId: careRecipientId, shared: shared);
