import 'package:flutter/material.dart';

import 'organization_controller.dart';

/// Gestion des comptes rattachés à la structure partenaire.
class OrganizationTeamCard extends StatefulWidget {
  const OrganizationTeamCard({
    super.key,
    required this.controller,
  });

  final OrganizationController controller;

  @override
  State<OrganizationTeamCard> createState() => _OrganizationTeamCardState();
}

class _OrganizationTeamCardState extends State<OrganizationTeamCard> {
  final _emailCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.loadStaff();
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await widget.controller.addStaffMember(_emailCtrl.text);
    if (ok && mounted) {
      _emailCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ajoute un collègue ou bénévole déjà inscrit sur Simone par son e-mail.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _emailCtrl,
                    enabled: !ctrl.busy,
                    keyboardType: TextInputType.emailAddress,
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'E-mail du collègue',
                      hintText: 'collegue@mairie.fr',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: ctrl.busy ? null : _submit,
                  child: Text(ctrl.busy ? 'Ajout...' : 'Ajouter'),
                ),
              ],
            ),
            if (ctrl.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    ctrl.error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ),
            if (ctrl.info != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    ctrl.info!,
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Text('Membres actuels', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            if (ctrl.loadingStaff)
              const Center(child: CircularProgressIndicator())
            else if (ctrl.staff.isEmpty)
              const Text('Aucun membre listé pour le moment.')
            else
              ...ctrl.staff.map(
                (member) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(member.label),
                  subtitle: member.displayName != null ? Text(member.email) : null,
                ),
              ),
          ],
        );
      },
    );
  }
}
