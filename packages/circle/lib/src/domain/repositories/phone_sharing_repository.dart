import 'package:vca_shared/vca_shared.dart';

import '../entities/phone_sharing.dart';

/// Le choix du compte connecté de partager son numéro avec le bouton SOS, cercle
/// par cercle (`circle_members.phone_shared_with_elder`).
abstract interface class PhoneSharingRepository {
  /// Son rôle et son choix dans le cercle de [careRecipientId]. Hors du cercle :
  /// ni principal, ni partagé.
  Future<Result<PhoneSharing>> myPhoneSharing({required String careRecipientId});

  /// Coche ou décoche son choix dans le cercle de [careRecipientId].
  Future<Result<void>> setPhoneSharedWithElder({required String careRecipientId, required bool shared});
}
