import 'package:flutter/material.dart';

import '../domain/entities/organization.dart';
import 'organization_controller.dart';

/// Formulaire pour inscrire sa structure ou modifier ses informations.
class OrganizationFormCard extends StatefulWidget {
  const OrganizationFormCard({
    super.key,
    required this.controller,
    this.onSaved,
  });

  final OrganizationController controller;
  final ValueChanged<Organization>? onSaved;

  @override
  State<OrganizationFormCard> createState() => _OrganizationFormCardState();
}

class _OrganizationFormCardState extends State<OrganizationFormCard> {
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  OrganizationType _type = OrganizationType.association;
  String? _syncedOrgId;

  @override
  void initState() {
    super.initState();
    _syncFromController();
    widget.controller.addListener(_syncFromController);
  }

  @override
  void didUpdateWidget(covariant OrganizationFormCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncFromController);
      widget.controller.addListener(_syncFromController);
      _syncFromController();
    }
  }

  void _syncFromController() {
    final org = widget.controller.organization;
    if (org != null && org.id != _syncedOrgId) {
      _syncedOrgId = org.id;
      _nameCtrl.text = org.name;
      _addressCtrl.text = org.address;
      _type = org.type;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromController);
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final saved = await widget.controller.save(
      name: _nameCtrl.text,
      type: _type,
      address: _addressCtrl.text,
    );
    if (saved && widget.controller.organization != null) {
      widget.onSaved?.call(widget.controller.organization!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isEditing = ctrl.organization != null;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEditing ? 'Modifier ma structure' : 'Inscrire ma structure',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  isEditing
                      ? 'Mets à jour les informations visibles par les familles.'
                      : 'Renseigne ta structure (association, CCAS, mairie ou EHPAD) pour publier des activités.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameCtrl,
                  enabled: !ctrl.busy,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Nom de la structure',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<OrganizationType>(
                  initialValue: _type,
                  decoration: const InputDecoration(
                    labelText: 'Type de structure',
                    border: OutlineInputBorder(),
                  ),
                  items: OrganizationType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.label),
                        ),
                      )
                      .toList(),
                  onChanged: ctrl.busy
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _type = value);
                          }
                        },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addressCtrl,
                  enabled: !ctrl.busy,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: 'Adresse',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: ctrl.busy ? null : _submit,
                  child: Text(
                    ctrl.busy
                        ? 'Enregistrement...'
                        : (isEditing
                            ? 'Enregistrer les modifications'
                            : 'Inscrire ma structure'),
                  ),
                ),
                if (ctrl.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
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
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        ctrl.info!,
                        style: TextStyle(color: theme.colorScheme.primary),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
