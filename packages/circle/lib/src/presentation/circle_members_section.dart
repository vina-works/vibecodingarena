import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/circle_invitation.dart';
import '../domain/entities/circle_member.dart';
import '../domain/usecases/create_circle_invitation.dart';
import '../domain/usecases/create_elder_account.dart';
import '../domain/usecases/list_circle_members.dart';
import '../domain/usecases/list_pending_invitations.dart';
import '../domain/usecases/revoke_circle_invitation.dart';
import 'elder_account_page.dart';
import 'invite_member_page.dart';

/// Libellé montré quand la base ne laisse pas lire le nom d'un membre.
const circleMemberFallbackName = 'Membre du cercle';

/// Les membres du cercle d'une personne aidée, avec leur nom et leur rôle, puis
/// les invitations en attente.
/// Le parent lui donne une `key` par personne aidée : changer de proche recharge la liste.
class CircleMembersSection extends StatefulWidget {
  const CircleMembersSection({
    super.key,
    required this.careRecipientId,
    required this.careRecipientName,
    required this.listCircleMembers,
    this.currentProfileId,
    this.createElderAccount,
    this.hasElderAccount = false,
    this.onElderAccountCreated,
    this.listPendingInvitations,
    this.revokeCircleInvitation,
    this.createCircleInvitation,
    this.invitationLinkBase,
  });

  final String careRecipientId;
  final String careRecipientName;
  final ListCircleMembers listCircleMembers;

  /// Le profil connecté : s'il est le `principal` du cercle, il peut créer le compte Aîné.
  final String? currentProfileId;
  final CreateElderAccount? createElderAccount;

  /// Vrai quand la personne aidée a déjà un compte Aîné : le bouton de création disparaît.
  final bool hasElderAccount;

  /// Appelée une fois le compte Aîné créé, pour que le parent recharge la fiche.
  final VoidCallback? onElderAccountCreated;

  /// Sans elle, l'écran ne montre pas les invitations en attente.
  final ListPendingInvitations? listPendingInvitations;

  /// Sans elle, personne ne voit le bouton « Annuler l'invitation ».
  final RevokeCircleInvitation? revokeCircleInvitation;

  /// Sans elles deux, personne ne voit le bouton « Inviter un membre ».
  final CreateCircleInvitation? createCircleInvitation;
  final Uri? invitationLinkBase;

  @override
  State<CircleMembersSection> createState() => _CircleMembersSectionState();
}

class _CircleMembersSectionState extends State<CircleMembersSection> {
  /// Null pendant le chargement.
  Result<List<CircleMember>>? _members;

  /// Null pendant le chargement, ou sans [CircleMembersSection.listPendingInvitations].
  Result<List<CircleInvitation>>? _invitations;

  /// L'invitation en cours d'annulation : les boutons restent désactivés jusqu'à la réponse.
  String? _revokingId;
  String? _revokeError;

  /// Un compte vient d'être créé ici : la fiche du parent, rechargée, le dira à son tour.
  bool _elderAccountCreated = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadInvitations();
  }

  /// À part des membres : une erreur sur les invitations ne cache pas le cercle.
  Future<void> _loadInvitations() async {
    final invitations = await widget.listPendingInvitations?.call(careRecipientId: widget.careRecipientId);
    if (mounted) setState(() => _invitations = invitations);
  }

  Future<void> _revoke(RevokeCircleInvitation revoke, CircleInvitation invitation) async {
    setState(() {
      _revokingId = invitation.id;
      _revokeError = null;
    });
    final res = await revoke(invitationId: invitation.id);
    if (!mounted) return;
    setState(() {
      _revokingId = null;
      res.when(
        ok: (_) => _invitations = _invitations?.when(
          ok: (list) => Result.ok([...list]..removeWhere((i) => i.id == invitation.id)),
          err: Result.err,
        ),
        err: (error) => _revokeError = error.message,
      );
    });
    if (res.isOk) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Invitation annulée.')));
    } else if (res case Err(:final error)
        when error.code == AppErrorCode.conflict || error.code == AppErrorCode.notFound) {
      // L'invitation a déjà été acceptée ou n'existe plus : on recharge les invitations
      // et les membres pour que l'écran reflète la base sans garder d'invitation fantôme.
      unawaited(_loadInvitations());
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final members = await widget.listCircleMembers(careRecipientId: widget.careRecipientId);
    if (mounted) setState(() => _members = members);
  }

  void _retry() {
    setState(() => _members = null);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Le cercle de ${widget.careRecipientName}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ..._content(),
        ..._invitationRows(),
        // Caché aux autres membres ; `create_circle_invitation` les refuse de toute façon (42501).
        if ((widget.createCircleInvitation, widget.invitationLinkBase, _isPrincipal())
            case (final create?, final base?, true))
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.mail_outline),
              label: const Text('Inviter un membre'),
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => InviteMemberPage(
                    careRecipientId: widget.careRecipientId,
                    careRecipientName: widget.careRecipientName,
                    createCircleInvitation: create,
                    linkBase: base,
                  ),
                ));
                // L'invitation créée sur la page doit apparaître dans la liste.
                if (mounted) unawaited(_loadInvitations());
              },
            ),
          ),
        // Caché aux autres membres ; la fonction serveur les refuse de toute façon (403).
        // Caché aussi une fois le compte créé : le serveur refuserait le second (409).
        if ((widget.createElderAccount, _isPrincipal(), widget.hasElderAccount || _elderAccountCreated)
            case (final create?, true, false))
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Créer son compte Aîné'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ElderAccountPage(
                  careRecipientId: widget.careRecipientId,
                  careRecipientName: widget.careRecipientName,
                  createElderAccount: ({required careRecipientId, required email, required password}) async {
                    final res = await create(careRecipientId: careRecipientId, email: email, password: password);
                    if (res.isOk && mounted) {
                      setState(() => _elderAccountCreated = true);
                      widget.onElderAccountCreated?.call();
                    }
                    return res;
                  },
                ),
              )),
            ),
          ),
      ],
    );
  }

  bool _isPrincipal() =>
      _members?.when(
        // Comme la base : un principal encore invité n'a pas les droits du principal.
        ok: (list) => list.any((m) =>
            m.profileId == widget.currentProfileId && m.role == CircleMemberRole.principal && !m.isPending),
        err: (_) => false,
      ) ??
      false;

  List<Widget> _content() {
    final members = _members;
    if (members == null) {
      return const [Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement des membres du cercle'))];
    }
    return members.when(
      ok: (list) => list.isEmpty
          ? const [Text("Ce cercle n'a encore aucun membre.")]
          : [
              for (final m in list)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(m.name ?? circleMemberFallbackName),
                  trailing: Text(m.isPending ? invitedLabel : circleMemberRoleLabel(m.role)),
                ),
            ],
      err: (error) => [
        Semantics(liveRegion: true, child: Text(error.message)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: _retry, child: const Text('Réessayer')),
        ),
      ],
    );
  }

  List<Widget> _invitationRows() {
    // Le bouton est caché aux autres membres ; la base les refuse de toute façon (42501).
    final revoke = _isPrincipal() ? widget.revokeCircleInvitation : null;
    return [
      ...?_invitations?.when(
        ok: (list) => [
          for (final i in list)
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(i.email),
              trailing: const Text(invitedLabel),
              subtitle: revoke == null
                  ? null
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _revokingId == null ? () => _revoke(revoke, i) : null,
                        child: Text("Annuler l'invitation", semanticsLabel: "Annuler l'invitation de ${i.email}"),
                      ),
                    ),
            ),
        ],
        err: (error) => [Semantics(liveRegion: true, child: Text(error.message))],
      ),
      if (_revokeError case final error?) Semantics(liveRegion: true, child: Text(error)),
    ];
  }
}

/// Le statut d'une invitation en attente, et d'une ligne du cercle pas encore acceptée.
const invitedLabel = 'Invité';

/// Le rôle tel qu'on le montre à l'écran.
String circleMemberRoleLabel(CircleMemberRole role) => switch (role) {
      CircleMemberRole.principal => 'Principal',
      CircleMemberRole.membre => 'Membre',
    };
