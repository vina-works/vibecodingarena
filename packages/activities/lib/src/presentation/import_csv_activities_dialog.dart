import 'package:flutter/material.dart';

import '../domain/entities/csv_activity_row.dart';
import 'activities_controller.dart';
import 'csv_picker.dart';
import 'date_format.dart';

/// Modale d'import en lot d'un programme CSV pour mairies, CCAS et associations.
class ImportCsvActivitiesDialog extends StatefulWidget {
  const ImportCsvActivitiesDialog({
    super.key,
    required this.controller,
    required this.organizationId,
  });

  final ActivitiesController controller;
  final String organizationId;

  @override
  State<ImportCsvActivitiesDialog> createState() =>
      _ImportCsvActivitiesDialogState();
}

class _ImportCsvActivitiesDialogState extends State<ImportCsvActivitiesDialog> {
  final _csvCtrl = TextEditingController();
  CsvParseResult? _preview;

  @override
  void dispose() {
    _csvCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final content = await pickCsvFromDevice();
    if (content != null && mounted) {
      _csvCtrl.text = content;
      _analyze();
    }
  }

  void _analyze() {
    setState(() {
      _preview = widget.controller.previewCsvImport(_csvCtrl.text);
    });
  }

  Future<void> _importValid() async {
    final preview = _preview;
    if (preview == null || preview.validRows.isEmpty) return;

    final count = await widget.controller.importCsvActivities(
      organizationId: widget.organizationId,
      rows: preview.validRows,
    );
    if (count > 0 && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final preview = _preview;
        final validCount = preview?.validRows.length ?? 0;

        return AlertDialog(
          title: const Text('Importer un programme CSV'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Colonnes : titre;theme;debut;fin;lieu;places;description;plain_pied;accompagnant',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: ctrl.busy ? null : _pickFile,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Choisir un fichier CSV'),
                      ),
                      OutlinedButton.icon(
                        onPressed: ctrl.busy ? null : _analyze,
                        icon: const Icon(Icons.preview_outlined),
                        label: const Text("Analyser l'aperçu"),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _csvCtrl,
                    enabled: !ctrl.busy,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Contenu CSV',
                      hintText:
                          'titre;theme;debut;fin;lieu;places;description;plain_pied;accompagnant\n'
                          'Thé dansant;Sortie;13/12/2026 15:00;13/12/2026 17:00;Salle des fêtes;40;;oui;oui',
                    ),
                  ),
                  if (preview != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      '${preview.validRows.length} activité(s) prête(s), ${preview.errors.length} erreur(s)',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    for (final row in preview.validRows)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.check_circle_outline,
                          color: theme.colorScheme.primary,
                        ),
                        title: Text('${row.title} (${row.theme})'),
                        subtitle: Text(
                          '${formatActivitySlot(row.startsAt, row.endsAt)} | ${row.location} | ${row.capacity} places',
                        ),
                      ),
                    for (final err in preview.errors)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.error_outline,
                          color: theme.colorScheme.error,
                        ),
                        title: Text(
                          err.message,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  ctrl.busy ? null : () => Navigator.of(context).pop(false),
              child: const Text('Fermer'),
            ),
            FilledButton(
              onPressed: ctrl.busy || validCount == 0 ? null : _importValid,
              child: Text(
                ctrl.busy
                    ? 'Import...'
                    : 'Importer ($validCount)',
              ),
            ),
          ],
        );
      },
    );
  }
}
