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
                            child: Row(
                              children: [
                                _PersonAvatar(
                                  name: resident.fullName,
                                  photoUrl: resident.photoUrl,
                                  radius: 14,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    resident.fullName,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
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

class _PersonAvatar extends StatelessWidget {
  const _PersonAvatar({
    required this.name,
    this.photoUrl,
    this.radius = 16,
  });

  final String name;
  final String? photoUrl;
  final double radius;

  static String _initials(String raw) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final initials = _initials(name);
    final url = photoUrl?.trim();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        child: (url != null && url.isNotEmpty)
            ? ClipOval(
                child: Image.network(
                  url,
                  width: radius * 2,
                  height: radius * 2,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Text(
                    initials,
                    style: TextStyle(fontSize: radius * 0.78),
                  ),
                ),
              )
            : Text(
                initials,
                style: TextStyle(fontSize: radius * 0.78),
              ),
      ),
    );
  }
}
