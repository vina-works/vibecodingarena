import 'package:flutter/material.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_ocr/vca_ocr.dart';

import 'ehpad_journal_controller.dart';
import 'journal_dates.dart';
import 'photo_picker.dart';

/// Espace de publication de nouvelles pour une structure de type EHPAD.
class EhpadJournalPage extends StatefulWidget {
  const EhpadJournalPage({
    super.key,
    required this.ehpadId,
    required this.ehpadName,
    required this.controller,
    this.dictation,
    this.ocrController,
    this.pickOcrImage,
  });

  final String ehpadId;
  final String ehpadName;
  final EhpadJournalController controller;
  final TextDictationController? dictation;
  final OcrController? ocrController;
  final Future<OcrImageInput?> Function()? pickOcrImage;

  @override
  State<EhpadJournalPage> createState() => _EhpadJournalPageState();
}

class _EhpadJournalPageState extends State<EhpadJournalPage> {
  final _contentCtrl = TextEditingController();
  final _moodCtrl = TextEditingController();
  final _mealCtrl = TextEditingController();
  String? _loadedEhpadId;

  @override
  void initState() {
    super.initState();
    _syncEhpad();
  }

  @override
  void didUpdateWidget(covariant EhpadJournalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncEhpad();
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    _moodCtrl.dispose();
    _mealCtrl.dispose();
    super.dispose();
  }

  void _syncEhpad() {
    if (_loadedEhpadId != widget.ehpadId) {
      _loadedEhpadId = widget.ehpadId;
      widget.controller.loadResidents(widget.ehpadId);
    }
  }

  Future<void> _scanDocument() async {
    final ocrCtrl = widget.ocrController;
    if (ocrCtrl == null) return;
    final extracted = await showDialog<String>(
      context: context,
      builder: (_) => OcrScanDialog(
        controller: ocrCtrl,
        pickImage: widget.pickOcrImage ?? pickPhotoFromDevice,
        title: 'Lire un document (OCR)',
        description:
            'Choisis une photo ou un document pour pré-remplir la nouvelle.',
        progressLabel: 'Lecture du document en cours...',
      ),
    );
    if (extracted == null || !mounted) return;
    final clean = extracted.trim();
    if (clean.isEmpty) return;
    final current = _contentCtrl.text;
    if (current.trim().isEmpty) {
      _contentCtrl.text = clean;
    } else {
      _contentCtrl.text = '$current\n\n$clean';
    }
  }

  Future<void> _submit() async {
    final ok = await widget.controller.publishEntry(
      ehpadId: widget.ehpadId,
      content: _contentCtrl.text,
      mood: _moodCtrl.text,
      meal: _mealCtrl.text,
    );
    if (ok && mounted) {
      _contentCtrl.clear();
      _moodCtrl.clear();
      _mealCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        if (widget.dictation != null) widget.dictation!,
      ]),
      builder: (context, _) {
        final ctrl = widget.controller;
        final dictating = widget.dictation?.isActive ?? false;
        if (ctrl.loadingResidents) {
          return const Center(child: CircularProgressIndicator());
        }

        if (ctrl.residents.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Journal EHPAD : ${widget.ehpadName}',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Aucun résident rattaché à ton établissement pour le moment.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Journal EHPAD : ${widget.ehpadName}',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: ctrl.selectedResidentId,
                            decoration: const InputDecoration(
                              labelText: 'Résident',
                            ),
                            items: ctrl.residents
                                .map(
                                  (r) => DropdownMenuItem(
                                    value: r.id,
                                    child: Row(
                                      children: [
                                        _PersonAvatar(
                                          name: r.fullName,
                                          photoUrl: r.photoUrl,
                                          radius: 14,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            r.fullName,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: ctrl.busy
                                ? null
                                : (v) {
                                    if (v != null) ctrl.selectResident(v);
                                  },
                          ),
                          const SizedBox(height: 12),
                          if (widget.ocrController != null) ...[
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: ctrl.busy ? null : _scanDocument,
                                icon: const Icon(
                                  Icons.document_scanner_outlined,
                                ),
                                label: const Text('Lire un document (OCR)'),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _contentCtrl,
                            enabled: !ctrl.busy && !dictating,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Nouvelle du jour',
                              hintText: 'Ex. Atelier jardinage ce matin...',
                            ),
                          ),
                          if (widget.dictation != null) ...[
                            const SizedBox(height: 8),
                            TextDictationBar(
                              controller: widget.dictation!,
                              targetController: _contentCtrl,
                              enabled: !ctrl.busy,
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _moodCtrl,
                                  enabled: !ctrl.busy,
                                  decoration: const InputDecoration(
                                    labelText: 'Humeur (optionnel)',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: _mealCtrl,
                                  enabled: !ctrl.busy,
                                  decoration: const InputDecoration(
                                    labelText: 'Repas (optionnel)',
                                  ),
                                ),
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
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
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
                                  style: TextStyle(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 14),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed:
                                  (ctrl.busy || dictating) ? null : _submit,
                              icon: const Icon(Icons.send),
                              label: Text(
                                ctrl.busy
                                    ? 'Publication...'
                                    : 'Publier dans le journal',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Nouvelles publiées', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (ctrl.loadingEntries)
                    const Center(child: CircularProgressIndicator())
                  else if (ctrl.entries.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Aucune nouvelle publiée pour ce résident.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else
                    ...ctrl.entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(16),
                            title: Text(entryDateLabel(entry.entryDate)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text(entry.content),
                                if (entry.mood != null)
                                  Text('Humeur : ${entry.mood}'),
                                if (entry.meal != null)
                                  Text('Repas : ${entry.meal}'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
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
