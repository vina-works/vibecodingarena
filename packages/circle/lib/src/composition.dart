import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_care_recipient_repository.dart';
import 'data/repositories/supabase_circle_invitation_repository.dart';
import 'data/repositories/supabase_elder_account_repository.dart';
import 'domain/usecases/accept_circle_invitation.dart';
import 'domain/usecases/create_care_recipient.dart';
import 'domain/usecases/create_elder_account.dart';
import 'domain/usecases/get_linked_care_recipient.dart';
import 'domain/usecases/invite_to_circle.dart';
import 'domain/usecases/list_circle_members.dart';
import 'domain/usecases/list_my_care_recipients.dart';
import 'domain/usecases/update_care_recipient_city.dart';
import 'domain/usecases/update_care_recipient_interests.dart';
import 'presentation/circle_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class CircleFeature {
  CircleFeature(this.client);

  final SupabaseClient client;

  /// Le jeton du lien d'invitation reçu par e-mail (`?invitation=...`). Le lien
  /// ouvre l'app web : sur mobile, aucun lien n'ouvre encore l'app installée.
  String? get _invitationToken => kIsWeb ? Uri.base.queryParameters['invitation'] : null;

  late final _repository = SupabaseCareRecipientRepository(client);
  late final ListMyCareRecipients _listMyCareRecipients = makeListMyCareRecipients(repository: _repository);
  late final CreateCareRecipient _createCareRecipient = makeCreateCareRecipient(repository: _repository);
  late final UpdateCareRecipientCity _updateCareRecipientCity = makeUpdateCareRecipientCity(repository: _repository);
  late final UpdateCareRecipientInterests _updateCareRecipientInterests =
      makeUpdateCareRecipientInterests(repository: _repository);

  late final ListCircleMembers _listCircleMembers = makeListCircleMembers(repository: _repository);
  late final CreateElderAccount _createElderAccount =
      makeCreateElderAccount(repository: SupabaseElderAccountRepository(client));

  late final _invitations = SupabaseCircleInvitationRepository(client);
  late final InviteToCircle _inviteToCircle = makeInviteToCircle(repository: _invitations);
  late final AcceptCircleInvitation _acceptCircleInvitation = makeAcceptCircleInvitation(repository: _invitations);

  Widget page({required ValueChanged<String?> onCareRecipientSelected}) => CirclePage(
        onCareRecipientSelected: onCareRecipientSelected,
        listMyCareRecipients: _listMyCareRecipients,
        createCareRecipient: _createCareRecipient,
        listCircleMembers: _listCircleMembers,
        currentProfileId: client.auth.currentUser?.id,
        createElderAccount: _createElderAccount,
        updateCareRecipientCity: _updateCareRecipientCity,
        updateCareRecipientInterests: _updateCareRecipientInterests,
        inviteToCircle: _inviteToCircle,
        acceptCircleInvitation: _acceptCircleInvitation,
        invitationToken: _invitationToken,
      );
}

/// Pour l'app Aîné : la personne aidée liée au compte connecté. Une fonction à part
/// plutôt qu'un membre de [CircleFeature], dont la signature ne change pas.
GetLinkedCareRecipient composeGetLinkedCareRecipient(SupabaseClient client) =>
    makeGetLinkedCareRecipient(repository: SupabaseCareRecipientRepository(client));
