import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/circle_member.dart';
import '../domain/usecases/create_elder_account.dart';
import '../domain/usecases/list_circle_members.dart';
import 'elder_account_page.dart';

/// Libellé montré quand la base ne laisse pas lire le nom d'un membre.
const circleMemberFallbackName = 'Membre du cercle';

/// Les membres du cercle d'une personne aidée, avec leur nom et leur rôle.
/// Le parent lui donne une `key` par personne aidée : changer de proche recharge la liste.
class CircleMembersSection extends StatefulWidget {
  const CircleMembersSection({
    super.key,
    required this.careRecipientId,
    required this.careRecipientName,
    required this.listCircleMembers,
    this.currentProfileId,
    this.createElderAccount,
  });

  final String careRecipientId;
  final String careRecipientName;
  final ListCircleMembers listCircleMembers;

  /// Le profil connecté : s'il est le `principal` du cercle, il peut créer le compte Aîné.
  final String? currentProfileId;
  final CreateElderAccount? createElderAccount;

  @override
  State<CircleMembersSection> createState() => _CircleMembersSectionState();
}

class _CircleMembersSectionState extends State<CircleMembersSection> {
  /// Null pendant le chargement.
  Result<List<CircleMember>>? _members;

  @override
  void initState() {
    super.initState();
    _load();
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
        // Caché aux autres membres ; la fonction serveur les refuse de toute façon (403).
        if ((widget.createElderAccount, _isPrincipal()) case (final create?, true))
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Créer son compte Aîné'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ElderAccountPage(
                  careRecipientId: widget.careRecipientId,
                  careRecipientName: widget.careRecipientName,
                  createElderAccount: create,
                ),
              )),
            ),
          ),
      ],
    );
  }

  bool _isPrincipal() =>
      _members?.when(
        ok: (list) => list.any((m) => m.profileId == widget.currentProfileId && m.role == CircleMemberRole.principal),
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
                  trailing: Text(circleMemberRoleLabel(m.role)),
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
}

/// Le rôle tel qu'on le montre à l'écran.
String circleMemberRoleLabel(CircleMemberRole role) => switch (role) {
      CircleMemberRole.principal => 'Principal',
      CircleMemberRole.membre => 'Membre',
    };
