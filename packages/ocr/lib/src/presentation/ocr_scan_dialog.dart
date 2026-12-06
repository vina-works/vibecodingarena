import 'package:flutter/material.dart';

import '../domain/entities/ocr_document.dart';
import 'ocr_controller.dart';

/// Boîte de dialogue pour sélectionner une affiche, lire son texte et le relire.
class OcrScanDialog extends StatefulWidget {
  const OcrScanDialog({
    super.key,
    required this.controller,
    required this.pickImage,
    this.title = 'Lire une affiche (OCR)',
    this.description = "Choisis une photo ou affiche d'activité pour pré-remplir la fiche.",
    this.pickLabel = 'Choisir une image',
    this.progressLabel = "Lecture de l'affiche en cours...",
  });

  final OcrController controller;
  final Future<OcrImageInput?> Function() pickImage;
  final String title;
  final String description;
  final String pickLabel;
  final String progressLabel;

  @override
  State<OcrScanDialog> createState() => _OcrScanDialogState();
}

class _OcrScanDialogState extends State<OcrScanDialog> {
  final _textCtrl = TextEditingController();
  String? _fileName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.clear();
    });
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _chooseAndExtract() async {
    final picked = await widget.pickImage();
    if (picked == null || !mounted) return;
    setState(() => _fileName = picked.fileName);

    final result = await widget.controller.extractFromImage(picked);
    if (result != null && mounted) {
      setState(() => _textCtrl.text = result.text);
    }
  }

  void _confirm() {
    final clean = _textCtrl.text.trim();
    if (clean.isEmpty) return;
    Navigator.of(context).pop(clean);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final hasText = _textCtrl.text.trim().isNotEmpty;

        return AlertDialog(
          title: Text(widget.title),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.description,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: ctrl.busy ? null : _chooseAndExtract,
                        icon: const Icon(Icons.document_scanner_outlined),
                        label: Text(widget.pickLabel),
                      ),
                      if (_fileName != null)
                        Text(_fileName!, style: theme.textTheme.bodySmall),
                    ],
                  ),
                  if (ctrl.busy) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(widget.progressLabel),
                        ),
                      ],
                    ),
                  ],
                  if (ctrl.error != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        ctrl.error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _textCtrl,
                    enabled: !ctrl.busy,
                    maxLines: 8,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Texte extrait',
                      hintText:
                          "Le texte reconnu apparaîtra ici. Tu peux le corriger avant d'importer.",
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: ctrl.busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: ctrl.busy || !hasText ? null : _confirm,
              child: const Text('Utiliser ce texte'),
            ),
          ],
        );
      },
    );
  }
}
