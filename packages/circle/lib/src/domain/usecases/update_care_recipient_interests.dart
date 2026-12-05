import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';
import '../entities/care_recipient_interests.dart';
import '../repositories/care_recipient_repository.dart';

typedef UpdateCareRecipientInterests = Future<Result<CareRecipient>> Function(
    {required String careRecipientId, required List<String> interests});

/// Remplace les centres d'intérêt d'une personne aidée. Une liste vide les efface ;
/// un centre d'intérêt vide, trop long, en double ou de trop est refusé ici, sans
/// rien demander à la base.
UpdateCareRecipientInterests makeUpdateCareRecipientInterests({required CareRecipientRepository repository}) =>
    ({required String careRecipientId, required List<String> interests}) async =>
        normalizeCareRecipientInterests(interests).when(
          ok: (clean) => repository.updateCareRecipientInterests(careRecipientId: careRecipientId, interests: clean),
          err: (error) async => Result.err(error),
        );
