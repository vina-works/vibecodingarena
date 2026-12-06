import 'package:vca_shared/vca_shared.dart';

import '../repositories/phone_sharing_repository.dart';

typedef SetPhoneSharedWithElder = Future<Result<void>> Function({required String careRecipientId, required bool shared});

SetPhoneSharedWithElder makeSetPhoneSharedWithElder({required PhoneSharingRepository repository}) =>
    repository.setPhoneSharedWithElder;
