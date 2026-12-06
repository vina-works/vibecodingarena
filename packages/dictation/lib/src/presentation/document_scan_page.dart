import 'package:flutter/material.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/proposals.dart';
import '../domain/usecases/add_proposals.dart';
import '../domain/usecases/extract_proposals_from_text.dart';
import 'proposals_form.dart';

/// D'où vient la photo du document.
enum DocumentImageSource { camera, gallery }

/// Ouvre l'appareil photo ou la galerie et rend l'image, ou null si l'aidant annule.
typedef PickDocumentImage = Future<OcrImageInput?> Function(DocumentImageSource source);

/// Écran « Lire un document » : photo, texte relu, puis propositions modifiables.
class DocumentScanPage extends StatefulWidget {
  const DocumentScanPage({
    super.key,
    required this.careRecipientId,
    required this.ocrController,
    required this.pickDocument,
    required this.extractProposals,
    required this.addProposals,
  });

  final String careRecipientId;
  final OcrController ocrController;
  final PickDocumentImage pickDocument;
  final ExtractProposalsFromText extractProposals;
  final AddProposals addProposals;

  @override
  State<DocumentScanPage> createState() => _DocumentScanPageState();
}

class _DocumentScanPageState extends State<DocumentScanPage> {
  String? _text;
  Proposals? _proposals;
  AppError? _error;
  bool _busy = false;

  Future<void> _pick(DocumentImageSource source) async {
    if (_busy) return;
    final text = await showDialog<String>(
      context: context,
      builder: (_) => OcrScanDialog(
        controller: widget.ocrController,
        pickImage: () => widget.pickDocument(source),
        title: 'Lire un document (OCR)',
        description:
            'Prends en photo un courrier, une ordonnance ou une facture. Relis le texte avant de créer les propositions.',
        pickLabel: source == DocumentImageSource.camera
            ? 'Prendre la photo'
            : 'Choisir une image',
        progressLabel: 'Lecture du document en cours...',
      ),
    );
    if (text == null || !mounted) return;
    setState(() {
      _text = text;
      _proposals = null;
      _error = null;
    });
    _extract();
  }

  Future<void> _extract() async {
    final text = _text;
    if (text == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _proposals = null;
    });
    final result = await widget.extractProposals(
      careRecipientId: widget.careRecipientId,
      text: text,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (result) {
        case Ok(:final value):
          _proposals = value;
        case Err(:final error):
          _error = error;
      }
    });
  }

  void _reset() {
    setState(() {
      _text = null;
      _proposals = null;
      _error = null;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lire un document')),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_busy) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(
                'Je cherche les tâches et les dépenses du document.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      final error = _error!;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  error.message,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : _extract,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _reset,
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Choisir un autre document'),
              ),
            ],
          ),
        ),
      );
    }

    if (_proposals != null) {
      final proposals = _proposals!;
      final titleMedium = Theme.of(context).textTheme.titleMedium;
      final isEmpty = proposals.tasks.isEmpty && proposals.expenses.isEmpty;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Texte lu', style: titleMedium),
          const SizedBox(height: 8),
          SelectableText(_text ?? ''),
          const SizedBox(height: 16),
          if (isEmpty)
            const Text("Je n'ai trouvé ni tâche ni dépense dans ce document.")
          else
            ProposalsForm(
              key: ObjectKey(proposals),
              careRecipientId: widget.careRecipientId,
              proposals: proposals,
              addProposals: widget.addProposals,
            ),
          const SizedBox(height: 16),
          Center(
            child: TextButton.icon(
              onPressed: _busy ? null : _reset,
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Choisir un autre document'),
            ),
          ),
        ],
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Prends en photo un courrier, une ordonnance ou une facture. Tu reliras le texte avant de créer les propositions.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _busy ? null : () => _pick(DocumentImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Prendre une photo'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(DocumentImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choisir un document'),
            ),
          ],
        ),
      ),
    );
  }
}
