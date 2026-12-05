import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/circle_member.dart';
import '../domain/usecases/list_circle_members.dart';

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
  });

  final String careRecipientId;
  final String careRecipientName;
  final ListCircleMembers listCircleMembers;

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
      ],
    );
  }

  List<Widget> _content() {
    final members = _members;
    if (members == null) {
      return const [Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement des membres du cercle'))];
    }
    return members.when(
      ok: (list) => list.isEmpty
          ? const [Text("Personne n'est encore inscrit dans ce cercle.")]
          : [
              for (final m in list)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(m.fullName ?? circleMemberFallbackName),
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
