import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';
import '../entities/care_recipient_city.dart';
import '../repositories/care_recipient_repository.dart';

typedef UpdateCareRecipientCity = Future<Result<CareRecipient>> Function(
    {required String careRecipientId, required String city});

/// Change la ville d'une personne aidée. Un champ vide efface la ville ; une ville
/// de mauvaise longueur est refusée ici, sans rien demander à la base.
UpdateCareRecipientCity makeUpdateCareRecipientCity({required CareRecipientRepository repository}) =>
    ({required String careRecipientId, required String city}) async => normalizeCareRecipientCity(city).when(
          ok: (cleanCity) => repository.updateCareRecipientCity(careRecipientId: careRecipientId, city: cleanCity),
          err: (error) async => Result.err(error),
        );
