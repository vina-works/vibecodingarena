import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';
import '../repositories/care_recipient_repository.dart';

typedef ListMyCareRecipients = Future<Result<List<CareRecipient>>> Function();

/// Les proches de l'utilisateur : ceux dont il fait partie du cercle.
ListMyCareRecipients makeListMyCareRecipients({required CareRecipientRepository repository}) =>
    repository.listMyCareRecipients;
