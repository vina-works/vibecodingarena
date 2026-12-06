import 'package:vca_shared/vca_shared.dart';

import '../entities/phone_sharing.dart';
import '../repositories/phone_sharing_repository.dart';

typedef GetMyPhoneSharing = Future<Result<PhoneSharing>> Function({required String careRecipientId});

GetMyPhoneSharing makeGetMyPhoneSharing({required PhoneSharingRepository repository}) =>
    repository.myPhoneSharing;
