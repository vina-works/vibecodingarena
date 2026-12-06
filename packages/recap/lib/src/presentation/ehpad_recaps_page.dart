import 'package:flutter/material.dart';

import 'monthly_recaps_section.dart';
import 'recap_controller.dart';

/// Page partenaire EHPAD permettant de consulter, générer et télécharger les
/// Carnets du mois de chaque résident.
class EhpadRecapsPage extends StatefulWidget {
  const EhpadRecapsPage({
    super.key,
    required this.ehpadId,
    required this.ehpadName,
    required this.controller,
    this.onOpenUrl,
  });

  final String ehpadId;
  final String ehpadName;
  final RecapController controller;
  final RecapUrlOpener? onOpenUrl;

  @override
  State<EhpadRecapsPage> createState() => _EhpadRecapsPageState();
}

class _EhpadRecapsPageState extends State<EhpadRecapsPage> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadResidents(widget.ehpadId);
  }

  @override
  void didUpdateWidget(covariant EhpadRecapsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ehpadId != widget.ehpadId) {
      widget.controller.loadResidents(widget.ehpadId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final residents = widget.controller.residents;
        final selectedId = widget.controller.selectedResidentId;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Carnets du mois',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Consulte et génère les PDF souvenirs des résidents de ${widget.ehpadName}.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  if (widget.controller.loadingResidents)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (residents.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'Aucun résident n\'est encore rattaché à cet EHPAD.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    )
                  else ...[
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: selectedId,
                      decoration: const InputDecoration(
                        labelText: 'Résident',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final resident in residents)
                          DropdownMenuItem(
                            value: resident.id,
                            child: Text(resident.fullName),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          widget.controller.selectResident(value);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    if (selectedId != null)
                      MonthlyRecapsSection(
                        controller: widget.controller,
                        careRecipientId: selectedId,
                        allowGenerate: true,
                        onOpenUrl: widget.onOpenUrl,
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
