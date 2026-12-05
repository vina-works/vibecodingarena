import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';
import '../repositories/care_recipient_repository.dart';

typedef GetLinkedCareRecipient = Future<Result<CareRecipient?>> Function();

/// La personne aidée dont le compte connecté est le compte Aîné lié, ou `null`
/// si la famille n'a encore lié aucune fiche à ce compte. À ne pas confondre avec
/// les proches du cercle familial (`ListMyCareRecipients`).
GetLinkedCareRecipient makeGetLinkedCareRecipient({required CareRecipientRepository repository}) =>
    repository.linkedCareRecipient;
