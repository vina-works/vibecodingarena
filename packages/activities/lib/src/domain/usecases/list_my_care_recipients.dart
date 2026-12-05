import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient_summary.dart';
import '../repositories/activity_management_repository.dart';

typedef ListMyCareRecipients = Future<Result<List<CareRecipientSummary>>>
    Function();

ListMyCareRecipients makeListMyCareRecipients({
  required ActivityManagementRepository repository,
}) {
  return () => repository.listMyCareRecipients();
}
