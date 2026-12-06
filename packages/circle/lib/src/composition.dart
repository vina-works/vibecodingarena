import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import 'data/repositories/supabase_care_recipient_repository.dart';
import 'data/repositories/supabase_circle_invitation_repository.dart';
import 'data/repositories/supabase_elder_account_repository.dart';
import 'data/repositories/supabase_invitation_acceptance_repository.dart';
import 'domain/entities/invitation_link.dart';
import 'domain/usecases/accept_circle_invitation.dart';
import 'domain/usecases/create_care_recipient.dart';
import 'domain/usecases/create_circle_invitation.dart';
import 'domain/usecases/create_elder_account.dart';
import 'domain/usecases/get_linked_care_recipient.dart';
import 'domain/usecases/list_circle_members.dart';
import 'domain/usecases/list_my_care_recipients.dart';
import 'domain/usecases/list_pending_invitations.dart';
import 'domain/usecases/preview_circle_invitation.dart';
import 'domain/usecases/revoke_circle_invitation.dart';
import 'domain/usecases/set_phone_shared.dart';
import 'domain/usecases/update_care_recipient_city.dart';
import 'domain/usecases/update_care_recipient_interests.dart';
import 'presentation/accept_invitation_page.dart';
import 'presentation/circle_page.dart';
import 'presentation/my_phone_section.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class CircleFeature {
  CircleFeature(this.client, {this.readMyPhone, this.saveMyPhone});

  final SupabaseClient client;
  final ReadMyPhone? readMyPhone;
  final SaveMyPhone? saveMyPhone;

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
  late final ListPendingInvitations _listPendingInvitations = makeListPendingInvitations(repository: _invitations);
  late final RevokeCircleInvitation _revokeCircleInvitation = makeRevokeCircleInvitation(repository: _invitations);
  late final SetPhoneShared _setPhoneShared = makeSetPhoneShared(repository: _repository);
  late final CreateCircleInvitation _createCircleInvitation = makeCreateCircleInvitation(repository: _invitations);

  Widget page({required ValueChanged<String?> onCareRecipientSelected}) => CirclePage(
        onCareRecipientSelected: onCareRecipientSelected,
        listMyCareRecipients: _listMyCareRecipients,
        createCareRecipient: _createCareRecipient,
        listCircleMembers: _listCircleMembers,
        currentProfileId: client.auth.currentUser?.id,
        createElderAccount: _createElderAccount,
        updateCareRecipientCity: _updateCareRecipientCity,
        updateCareRecipientInterests: _updateCareRecipientInterests,
        listPendingInvitations: _listPendingInvitations,
        revokeCircleInvitation: _revokeCircleInvitation,
        setPhoneShared: _setPhoneShared,
        readMyPhone: readMyPhone,
        saveMyPhone: saveMyPhone,
        createCircleInvitation: _createCircleInvitation,
        invitationLinkBase: invitationLinkBase(isWeb: kIsWeb, current: Uri.base, siteUrl: Env.siteUrl),
      );
}

/// Pour l'app Aîné : la personne aidée liée au compte connecté. Une fonction à part
/// plutôt qu'un membre de [CircleFeature], dont la signature ne change pas.
GetLinkedCareRecipient composeGetLinkedCareRecipient(SupabaseClient client) =>
    makeGetLinkedCareRecipient(repository: SupabaseCareRecipientRepository(client));

/// Construit l'écran ouvert par un lien d'invitation, pour le [token] lu dans le lien.
/// [onDone] reçoit la personne aidée dont le cercle vient d'être rejoint.
typedef AcceptInvitationPageBuilder = Widget Function({required String token, required ValueChanged<String> onDone});

/// Pour l'app qui reçoit le lien d'invitation : l'écran « Rejoindre le cercle ». Une
/// fonction à part plutôt qu'un membre de [CircleFeature], dont la signature ne change pas.
AcceptInvitationPageBuilder composeAcceptCircleInvitation(SupabaseClient client) {
  final repository = SupabaseInvitationAcceptanceRepository(client);
  final PreviewCircleInvitation preview = makePreviewCircleInvitation(repository: repository);
  final AcceptCircleInvitation accept = makeAcceptCircleInvitation(repository: repository);
  return ({required token, required onDone}) => AcceptInvitationPage(
        token: token,
        previewCircleInvitation: preview,
        acceptCircleInvitation: accept,
        onDone: onDone,
      );
}
