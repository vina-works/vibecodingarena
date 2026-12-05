import 'package:vca_shared/vca_shared.dart';

import '../entities/payer.dart';
import '../repositories/task_repository.dart';

typedef ListPayers = Future<Result<List<Payer>>> Function(String careRecipientId);

/// Les membres du cercle à proposer comme payeur d'une dépense.
ListPayers makeListPayers({required TaskRepository repository}) =>
    (String careRecipientId) => repository.listPayers(careRecipientId: careRecipientId);
